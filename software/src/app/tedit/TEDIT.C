#include "/LIB80/INCLUDE/GPU.H"
/* Use the existing FIFO retry and vblank routines. Coordinates are
 * already clipped and aligned on the editor's cell grid. */
extern int gpu_sys_init(void);
extern int gpu_sys_shutdown(void);
extern int gpu_sys_present(void);
extern int gpu_sys_command(int,int,char *);
static unsigned int packet[7];
void box(int x,int y,int w,int h,int c){
    packet[0]=x;packet[1]=y;packet[2]=w;packet[3]=h;packet[4]=c;
    gpu_sys_command(GPU_OP_FILL,2,(char *)packet);
}
void glyph(int x,int y,int c,int f){
    packet[0]=x;packet[1]=y;packet[2]=c|(f<<8);packet[3]=0;
    gpu_sys_command(GPU_OP_CHAR,1,(char *)packet);
}
void han(int x,int y,int index,int f){
    packet[0]=x;packet[1]=y;packet[2]=index;packet[3]=f;
    gpu_sys_command(GPU_OP_CJK,1,(char *)packet);
}
void labeltext(int x,int y,char *s,int f){
    while(*s && x<=632){
        if(*s!=32)glyph(x,y,*s,f);
        x+=8;s++;
    }
}
#include "/LIB80/INCLUDE/FS.H"
#include "/LIB80/INCLUDE/STRING.H"

extern int l80_syscall(int,int,int,int);
#define CAP 5120
#define BLOCK 4096
#define LAST 191
#define ROWS 24
char tempname[76], backup[76];
char py[10];
int plen, choice, cand, cn;
/* IME */

/* Byte offsets always point to the beginning of a GB pair or CRLF. */
char buf[CAP+2], incoming[CAP+2], stage[512], clip[1024], name[64], path[64];
int size, pos, top, mark, clips, dirty, more, part, original, crlf;
unsigned int sector[LAST+1], tail[LAST+1], lines[LAST+1], columns[LAST+1];
unsigned char touched[ROWS];
int menu, item, done, alt, repaint, horizontal;
unsigned char color[4], palette[12]={0,255,3,28,224,252,31,227,146,73,17,37};
char *message;
int key(void){
    int a,k;
    for(;;){
        /* KEYBOARD.ASM WARM_MOD, both Alt bits, read only. */
        a=(*(volatile unsigned char *)0xff08)&12;
        if(a && !alt){alt=a; return 27;}
        alt=a;
        k=l80_syscall(33,0,0,0)&255;
        if(k) return k;
    }
}
int pair(char *s,int i,int n){
    unsigned char a,b;
    if(i+1>=n)return 0;
    a=s[i]; b=s[i+1];
    return (a>=161 && a<=254 && b>=161 && b<=254) || (a==13 && b==10);
}
int step(int i){return i+1+pair(buf,i,size);}
int start(int i){
    while(i && buf[i-1]!=10)i--;
    return i;
}
int finish(int i){
    while(i<size && buf[i]!=10)i++;
    if(i<size && i && buf[i-1]==13)i--;
    return i;
}
int width(int i){
    if(buf[i]==9)return 4;
    return step(i)-i;
}
int column(int p){
    int i,x;
    /* GB2312 takes two bytes and two columns. Only tabs expand. */
    x=0;i=p;
    while(i && buf[i-1]!=10){
        --i;
        x+=buf[i]==9?4:1;
    }
    return x;
}
int atcol(int i,int x){
    int w;
    while(x && i<size && buf[i]!=10 && buf[i]!=13){
        if((unsigned char)buf[i]<128 && buf[i]!=9){i++;x--;continue;}
        w=width(i);
        if(x<w)break;
        x-=w;i=step(i);
    }
    return i;
}
int previous(int i){
    int j;
    if(!i)return 0;
    if(buf[i-1]==10)return finish(start(i-1));
    if((unsigned char)buf[i-1]<128)return i-1;
    j=start(i);
    while(step(j)<i)j=step(j);
    return j;
}
int countlf(int n){
    int c;
    char *s;
    c=0;s=buf;
    while(n--)if(*s++==10)c++;
    return c;
}
void resetview(void){
    pos=top=horizontal=dirty=plen=0; mark=-1; repaint=2;
}
int lo(void){return mark>=0 && mark<pos?mark:pos;}
int hi(void){return mark>pos?mark:pos;}
void replace(char *s,int n){
    int a,b,r;
    a=lo(); b=hi();
    if(size-b+a+n>CAP){message="Segment full";return;}
    if(a==b && !n)return;
    if(b-a>2 || n>2 || (n && s[n-1]==10) || (a<b && buf[b-1]==10) || mark>=0)repaint=2;
    else {
        r=countlf(pos)-countlf(top);
        if(r>=0 && r<ROWS)touched[r]=2;
    }
    memmove(buf+a+n,buf+b,size-b);
    if(n)memcpy(buf+a,s,n);
    size+=n-(b-a); pos=a+n; mark=-1; dirty=1;
    if(top>a){top=start(a);repaint=2;}
}
void insert(unsigned int code){
    char v[2];
    if(code>255){v[0]=code>>8; v[1]=code; replace(v,2);}
    else {v[0]=code; replace(v,1);}
}
void copyclip(int cut){
    int n;
    n=hi()-lo();
    if(!n || n>1024){message="Select 1-1024 bytes";return;}
    memcpy(clip,buf+lo(),n); clips=n;
    if(cut)replace("",0);
    else {mark=-1;message="Copied";}
}

/* CF has no seek. Reopen and stream the prefix in sector-sized pieces. */
int transfer(int n,int writeout){
    int got;
    got=fs_read(stage,n);
    if(got!=n)return 0;
    if(writeout && fs_write(stage,n)!=n)return 0;
    return 1;
}
int prefix(int p,int writeout){
    unsigned int i;
    for(i=0;i<sector[p];i++)if(!transfer(512,writeout))return 0;
    return !tail[p] || transfer(tail[p],writeout);
}
/* Keep read-ahead across sequential page turns. A backward jump
 * or save invalidates it and uses the sector index instead. */
int pending;
void closeinput(void){
    if(pending)fs_close_read();
    pending=0;
}
int load(char *file,int p){
    int n,i,last,end,limit;
    limit=p<part && file==name ? (sector[p+1]-sector[p])*512+tail[p+1]-tail[p] : BLOCK;
    if(pending && file==name && p==part+1){
        n=fs_read(incoming+pending,limit+1-pending);
        if(n>=0)n+=pending;
    }else{
        closeinput();
        if(fs_open_read(file)==-1){message="Cannot open";return 0;}
        n=-1;
        if(prefix(p,0))n=fs_read(incoming,limit+1);
    }
    pending=0;
    if(n<0){fs_close_read();message="Read error";return 0;}
    memcpy(buf,incoming,n);
    more=n>limit;
    if(more && file==name && p<part)n=limit; /* exclude lookahead */
    else if(more){
        last=0; end=0;
        for(i=0;i<BLOCK;i+=1+pair(buf,i,n)){
            if(buf[i]==10 || (buf[i]==13 && buf[i+1]==10))
                last=i+1+pair(buf,i,n);
            if(i+1+pair(buf,i,n)<=BLOCK)end=i+1+pair(buf,i,n);
        }
        n=last>BLOCK/2?last:end;
    }
    if(!p){
        crlf=0;
        for(i=1;i<n;i++)if(buf[i]==10){crlf=buf[i-1]==13;break;}
    }
    if(more){
        pending=limit+1-n;
        memmove(incoming,incoming+n,pending);
    }else fs_close_read();
    size=original=n; part=p;
    if(name!=file)strcpy(name,file); resetview(); return 1;
}
void change(int forward){
    int p,n;
    if(mark>=0){message="Selection limited to this part";return;}
    if(dirty){message="Save before changing segment";return;}
    p=part;
    if(forward){
        if(!more)return;
        if(p==LAST){message="Segment limit";return;}
        n=tail[p]+size;
        sector[p+1]=sector[p]+n/512; tail[p+1]=n%512;
        lines[p+1]=lines[p]+countlf(size);
        columns[p+1]=column(size)+(start(size)?0:columns[p]);
        load(name,p+1);
    }else if(p && load(name,p-1)){
        pos=size;
        if(pos && buf[pos-1]==10)pos=previous(pos);
    }
}
/* The kernel reader and writer share one sector buffer. Never read
 * while a partial output sector is pending in the kernel. */
int stream(void){
    int n,i,k;
    unsigned int j;
    for(j=0;j<sector[part];j++)if(!transfer(512,1))return 0;
    n=tail[part];
    if(n && !transfer(n,0))return 0;
    /* Preserve the partial prefix in the spare window while skipping. */
    if(more){
        memcpy(incoming,stage,n);
        i=original;
        while(i){
            k=i>512?512:i;
            if(!transfer(k,0))return 0;
            i-=k;
        }
        memcpy(stage,incoming,n);
    }
    i=0;
    while(i<size){
        k=size-i;
        if(k>512-n)k=512-n;
        memcpy(stage+n,buf+i,k);n+=k;i+=k;
        if(n==512){
            if(fs_write(stage,512)!=512)return 0;
            n=0;
        }
    }
    if(more){
        do{
            k=fs_read(stage+n,512-n);
            if(k<0)return 0;
            k+=n;n=0;
            if(k && fs_write(stage,k)!=k)return 0;
        }while(k==512);
    }
    return !n || fs_write(stage,n)==n;
}
int output(char *dest){
    int ok;
    if(fs_create_write(dest)==-1)return 0;
    if(part || more){
        ok=fs_open_read(name)!=-1;
        if(ok){ok=stream();fs_close_read();}
    }else ok=!size || fs_write(buf,size)==size;
    if(ok && fs_close_write()!=-1)return 1;
    fs_abort_write();return 0;
}

char *labels[]={"File","Option","Preference"};
char *entries[]={"New       F4","Open      F3","Save      F2","Save As   F5","Exit",
 "Select text","Copy","Cut","Paste","Select all (part)",
 "Bar foreground","Bar background","Text foreground","Text background","Defaults"};
int mx[3]={8,80,168};
char digits[7];
void number(int x,unsigned int n){
    int i;
    i=6; digits[i]=0;
    do{digits[--i]=48+n%10;n/=10;}while(n);
    labeltext(x,460,digits+i,color[0]);
}
void bars(int col){
    int i,x,y,f,b,j;
    char *s;
    f=color[0]; b=color[1];
    box(0,0,640,24,b);
    for(i=0;i<3;i++){
        x=mx[i];
        if(menu==i)box(x,0,8*strlen(labels[i])+16,24,f);
        labeltext(x+8,4,labels[i],menu==i?b:f);
    }
    labeltext(400,4,"Alt Menu    Shift IME",f);
    labeltext(608,4,cn?"CN":"EN",f);
    box(0,456,640,24,b);
    labeltext(8,460,"Ln       Col",f);
    number(32,lines[part]+countlf(pos)+1); number(112,col+1+(start(pos)?0:columns[part]));
    if(dirty)labeltext(160,460,"*",f);
    s=name[0]?name:"Untitled";
    for(i=0;s[i];i++)if(s[i]=='/' || s[i]==92){s+=i+1;i=-1;}
    labeltext(320-4*strlen(s),460,s,f);
    if(menu>=0)labeltext(424,460,menu==2?"Enter Color   Esc Close":"Enter Select  Esc Close",f);
    else if(message)labeltext(392,460,message,f);
    else if(mark>=0)labeltext(400,460,"Selecting: arrows adjust",f);
    else if(part || more){labeltext(512,460,"Part",f);number(552,part+1);if(more)labeltext(584,460,">",f);}
    if(menu>=0){
        x=mx[menu];
        box(x+4,28,184,112,73);
        box(x,24,184,112,b);
        for(i=0;i<5;i++){
            y=30+i*20;
            if(i==item)box(x+4,y,176,20,f);
            s=entries[5*menu+i];
            if(menu==1 && i==0 && mark>=0)s="Cancel selection";
            labeltext(x+12,y+2,s,i==item?b:f);
            if(menu==2 && i<4){
                box(x+148,y+2,28,16,i==item?b:f);
                box(x+152,y+4,20,12,color[i]);
            }
        }
    }
    if(plen){
        box(0,432,640,24,17);
        labeltext(8,436,py,255);
        if(cand>=0){
            for(j=0;j<9 && choice+j<ime_ccnt[cand];j++){
                i=ime_cboff[cand]+2*(choice+j);
                glyph(96+j*56,436,49+j,252);
                han(112+j*56,436,(ime_cgb[i]-161)*94+ime_cgb[i+1]-161,255);
            }
        }
    }
}
int rowcache[2], page;
char *dialog;
void draw(void){
    int i,x,y,r,w,col,row,a,b,e,selected,f,c,first;
    col=column(pos);
    if(col<horizontal || col>=horizontal+78){
        horizontal=col>40?col-40:0;repaint=2;
    }
    if(pos<top){top=start(pos);repaint=2;}
    row=countlf(pos)-countlf(top);
    if(row>=ROWS-(plen!=0)){
        top=start(pos);
        for(i=1;i<ROWS-(plen!=0);i++)top=start(top-1);
        row=ROWS-1-(plen!=0);repaint=2;
    }
    if(menu>=0 || plen || mark>=0)repaint=2;
    if(repaint)box(0,24,640,432,color[3]);
    a=lo();b=hi();first=top;
    for(r=0;r<ROWS && first<=size;r++){
        e=finish(first);
        if(repaint || r==row || r==rowcache[page] || touched[r]){
            if(touched[r])touched[r]--;
            y=24+18*r;
            if(!repaint)box(0,y,640,18,color[3]);
            i=first;x=1-horizontal;
            if(horizontal){
                i=atcol(first,horizontal);
                x+=column(i);
            }
            for(;i<e && x<79;i=step(i)){
                w=width(i);
                if(x>=1 && x+w<=79){
                    selected=i>=a && i<b;
                    f=color[2];
                    if(selected){box(x*8,y,w*8,18,f);f=color[3];}
                    c=(unsigned char)buf[i];
                    if(w==2)han(x*8,y,(c-161)*94+(unsigned char)buf[i+1]-161,f);
                    else if(c>32)glyph(x*8,y,c<127?c:63,f);
                }
                x+=w;
            }
        }
        if(e==size)break;
        first=step(e);
    }
    box(8+(col-horizontal)*8,40+18*row,8,2,color[2]);
    rowcache[page]=row; page^=1;
    if(repaint)repaint--;
    bars(col);
    if(dialog){
        box(44,200,560,80,73);
        box(40,196,560,80,color[1]);
        labeltext(56,208,dialog,color[0]);
        labeltext(56,240,path,color[0]);
        glyph(56+8*strlen(path),240,95,color[0]);
    }
    gpu_sys_present();
}
int prompt(char *label,int yesno){
    int n,k;
    n=0;path[0]=0;
    for(;;){
        dialog=label;draw();dialog=0;
        k=key();
        if(yesno || k==27 || (k==13 && n))repaint=2;
        if(yesno)return k=='y'||k=='Y';
        if(k==27)return 0;
        if(k==13 && n)return 1;
        if(k==8 && n)n--;
        if(k>=32 && k<127 && n<63)path[n++]=k;
        path[n]=0;
    }
}
int discard(void){return !dirty || prompt("Discard unsaved changes?  Y / N",1);}
void save(int ask){
    int exists,i,j;
    if(ask || !name[0]){
        if(!prompt("Save As   CF path (8.3)     Enter OK   Esc Cancel",0))return;
    }else strcpy(path,name);
    closeinput();
    exists=fs_open_read(path)!=-1;
    if(exists){
        fs_close_read();
        if(strcmp(path,name)){
            strcpy(stage,path);
            if(!prompt("Replace existing file?  Y / N",1))return;
            strcpy(path,stage);
        }
        j=0;
        for(i=0;path[i];i++)if(path[i]=='/' || path[i]==92)j=i+1;
        memcpy(tempname,path,j);strcpy(tempname+j,"TEDIT.$$");
        if(!output(tempname)){message="Check CF or TEDIT.$$";return;}
        /* Rename within the same directory. The kernel refuses an
         * existing backup. Keep both versions if rollback fails. */
        memcpy(backup,path,j);strcpy(backup+j,"TEDIT.BAK");
        if(l80_syscall(17,(int)path,(int)(backup+j),fs_getcwd())==-1){
            fs_delete(tempname);
            message="Check CF or TEDIT.BAK";return;
        }
        if(l80_syscall(17,(int)tempname,(int)(path+j),fs_getcwd())==-1){
            l80_syscall(17,(int)backup,(int)(path+j),fs_getcwd());
            message="Recover from TEDIT.$$";return;
        }
        fs_delete(backup);
    }else if(!output(path)){message="Save failed";return;}
    strcpy(name,path);dirty=0;original=size;message="Saved";
}
void defaults(void){color[0]=color[3]=0;color[1]=color[2]=255;}
void action(int id){
    int i,j;
    menu=-1;repaint=2;
    if(id==0 && discard()){closeinput();resetview();name[0]=size=part=more=0;crlf=1;}
    if(id==1 && discard() && prompt("Open   CF path (8.3)     Enter OK   Esc Cancel",0))load(path,0);
    if(id==2 || id==3)save(id==3);
    if(id==4 && discard())done=1;
    if(id==5)mark=mark<0?pos:-1;
    if(id==6 || id==7)copyclip(id==7);
    if(id==8){if(clips)replace(clip,clips);else message="Clipboard empty";}
    if(id==9){mark=0;pos=size;}
    if(id>=10){
        menu=2;
        if(id==14)defaults();
        else{
            i=id-10;
            for(j=0;j<12 && palette[j]!=color[i];j++);
            do{j=(j+1)%12;}while(palette[j]==color[i^1]);
            color[i]=palette[j];
        }
    }
}

void movevert(int dir,int n){
    int i,x,e,paging;
    paging=n>1;
    i=start(pos); x=column(pos);
    while(n--){
        if(dir<0){
            if(!i){if(i==start(pos)){change(0);return;}break;}
            i=start(i-1);
        }else{
            e=finish(i);
            if(e==size){if(i==start(pos)){change(1);return;}break;}
            i=step(e);
        }
    }
    pos=atcol(i,x);
    if(paging){top=i;repaint=2;}
}
void input(int k){
    int i;
    unsigned int code;
    if(menu>=0){
        repaint=2;
        if(k==27)menu=-1;
        if(k==17 || k==18)item=(item+(k==17?4:1))%5;
        if(k==19 || k==20){menu=(menu+(k==19?1:2))%3;item=0;}
        if(k==13)action(menu*5+item);
        return;
    }
    if(k==26){cn=!cn;plen=0;repaint=2;return;}
    if(cn && k>='a' && k<='z'){
        if(plen<8)py[plen++]=k;
        py[plen]=0;choice=0;cand=find_exact();return;
    }
    if(plen){
        repaint=2;
        if(k==27)plen=0;
        if(k==8){py[--plen]=0;choice=0;cand=find_exact();}
        if(k==20 && choice)choice-=9;
        if(k==19 && cand>=0 && choice+9<ime_ccnt[cand])choice+=9;
        if(k==32)k='1';
        if(k>='1' && k<='9' && cand>=0 && choice+k-'1'<ime_ccnt[cand]){
            i=ime_cboff[cand]+2*(choice+k-'1');
            insert(((unsigned int)ime_cgb[i]<<8)|ime_cgb[i+1]);plen=0;
        }
        return;
    }
    if(k==27){menu=item=0;return;}
    if(k==28)action(1);
    if(k==29)action(0);
    if(k==30)action(2);
    if(k==31)action(3);
    if(k==17 || k==23)movevert(-1,k==17?1:ROWS-1);
    if(k==18 || k==24)movevert(1,k==18?1:ROWS-1);
    if(k==19){if(pos<size)pos=step(pos);else change(1);}
    if(k==20){if(pos)pos=previous(pos);else change(0);}
    if(k==21)pos=start(pos);
    if(k==22)pos=finish(pos);
    if(k==8 || k==25){
        if(lo()==hi())mark=k==8?previous(pos):(pos<size?step(pos):pos);
        replace("",0);mark=-1;
    }
    if(k==13)replace(crlf?"\r\n":"\n",crlf?2:1);
    if(k==9)insert(9);
    if(k>=32 && k<=126){
        code=cn?cn_punct(k):0;
        insert(code?code:k);
    }
}
int main(void){
    int k;
    if(gpu_sys_init())return 1;
    defaults();menu=-1;resetview();crlf=1;
    fs_args(path,64);
    if(path[0])load(path,0);
    while(!done){
        draw();k=key();message=0;input(k);
    }
    closeinput();gpu_sys_shutdown();return 0;
}

