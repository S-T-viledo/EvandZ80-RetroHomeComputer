'use strict';
const c=document.querySelector('canvas'),g=c.getContext('2d'),W=480,H=270,F=256,
 cos=Math.cos,sin=Math.sin,abs=Math.abs,floor=Math.floor,dist=Math.hypot,
 frame=g.createImageData(W,H),pix=new Uint32Array(frame.data.buffer),depth=new Float32Array(W);
g.imageSmoothingEnabled=false;
let map;
function generate(){
 const rows=Array.from({length:21},()=>Array(21).fill('#'));
 const rand=n=>Math.floor(Math.random()*n);
 for(let j=1;j<20;j+=2)for(let i=1;i<20;i+=2){
   rows[j][i]='.';
   if(i>1&&(j==1||rand(2)))rows[j][i-1]='.';
   else if(j>1)rows[j-1][i]='.';
 }
 for(let n=0;n<90;n++){
   let i=1+rand(19),j=1+rand(19);
   if((i|j)&1)rows[j][i]='.'
 }
 for(let j=13;j<=19;j++)for(let i=5;i<=7;i++)rows[j][i]='.';
 rows[18][6]='@';rows[13][6]='e';rows[18][19]='k';rows[1][19]='X';
 rows[1][18]='.';rows[2][19]='.';rows[2][18]='.';
 // Preserve the approach even when the exit replaces a junction.
 rows[3][18]='.';
 const sites=[];
 for(let j=1;j<20;j+=2)for(let i=1;i<20;i+=2)
   if(rows[j][i]=='.'&&Math.hypot(i-6,j-18)>5)sites.push([i,j]);
 for(const k of 'eeeeeeaaaammm'){
   let [[i,j]]=sites.splice(rand(sites.length),1);rows[j][i]=k
 }
 return rows.map(r=>r.join(''))
}
const wall=(x,y)=>'# +X'.includes(map[floor(y)]?.[floor(x)]||'#');
let seed=178,random=()=>((seed=Math.imul(1664525,seed)+1013904223>>>0)/4294967296);
const clamp=n=>Math.max(0,Math.min(255,n|0));
function tex(type){
 let a=new Uint32Array(4096);
 for(let y=0;y<64;y++)for(let x=0;x<64;x++){
 let u=x%32,v=y%32,l=45+random()*13,r=.8,b=1.12,green=1,glow=0;
 if(type<2){
 l=type?39:58;l+=random()*12+(u>>3)*2;
 if(type&&y>17&&y<46&&x>4&&x<59)l=y%5<3?14:76;
 if(y<9||y>54){l=25+random()*8;if(y==8||y==55)l=100}
 if(y>46&&y<53){l=((x+y)>>3)&1?180:26;r=1.25;green=.57;b=.17}
 if(u==0||u==31||y==0||y==63)l=12;else if(u==1)l=99;
 if((u==4||u==27)&&(y==12||y==42))l=15;
 if(y>2&&y<6&&x>7&&x<56){glow=1;l=240;r=type?.23:1.5;green=type?1:.39;b=type?1:.09}
 }else if(type<4){
 l=(type==2?41:24)+random()*9;
 if(u==0||v==0)l=10;else if(u==1||v==1)l=58;
 if(type==3&&x>9&&x<54&&abs(y-32)<4){l=210;glow=1;r=.72;green=.92;b=1.1}
 if(type==2&&x>4&&x<12){l=y%5<2?12:55}
 }else{
 l=50+random()*13;r=1.4;green=.7;b=.32;
 if(x<7||x>56||y%8==0)l=18;
 if(abs(y-32)<4&&x>11&&x<52){l=232;r=type==4?1.4:.18;green=type==4?.18:1;b=.26;glow=1}
 }
 a[y*64+x]=clamp(l*r)|(clamp(l*green)<<8)|(clamp(l*b)<<16)|(glow<<24)
 }return a
}
const textures=Array.from({length:6},(_,i)=>tex(i));
function shade(t,k){
 if(t>>>24)k=.97;
 return 0xff000000|((t&255)*k|0)|(((t>>8&255)*k|0)<<8)|(((t>>16&255)*k|0)<<16)
}
function cast(x,y,dx,dy){
 let i=floor(x),j=floor(y),a=abs(1/(dx||1e-8)),b=abs(1/(dy||1e-8)),sx=dx<0?-1:1,sy=dy<0?-1:1,
 u=(dx<0?x-i:i+1-x)*a,v=(dy<0?y-j:j+1-y)*b,d,h;
 do{h=u<v;if(h){i+=sx;d=u;u+=a}else{j+=sy;d=v;v+=b}}while(!wall(i,j));
 return {d,i,j,h,t:h?y+d*dy:x+d*dx}
}
function art(draw){
 const a=document.createElement('canvas');a.width=a.height=64;const p=a.getContext('2d');
 draw((x,y,w,h,col)=>{p.fillStyle=col;p.fillRect(x,y,w,h)});return a
}
const black='#080c17',steel='#566779',light='#a8c1cc',orange='#ff6724',blue='#68fff6',white='#fff6d9';
const bot=art(B=>{
 for(let i=0;i<2;i++){
 let x=i?36:15;
 B(x,41,13,18,black);B(x+2,42,8,10,steel);B(x+2,46,8,2,orange);B(x-1,55,15,6,black);B(x,55,12,2,steel);
 x=i?46:4;B(x,18,14,25,black);B(x+1,19,12,9,'#9c3119');B(x+1,19,12,2,orange);B(x+3,31,8,9,steel);B(x+4,33,6,6,black);B(x+5,34,4,4,orange)
 }
 B(14,17,36,24,black);B(18,40,28,5,black);B(16,21,32,12,'#893922');B(17,21,30,3,orange);
 B(21,5,22,16,black);B(24,3,16,3,black);B(23,6,18,5,steel);B(24,6,16,1,light);
 B(23,12,18,5,'#be2200');B(25,13,14,3,orange);B(29,13,6,3,white);
 B(21,26,22,12,black);for(let i=23;i<42;i+=4)B(i,28,2,8,steel);B(29,38,6,3,orange)
});
const icons={e:bot};
for(const k of 'akm')icons[k]=art(B=>{
 const col=k=='a'?'#ffc23c':k=='m'?blue:orange;
 B(4,24,56,36,black);B(7,26,50,29,steel);B(7,26,50,4,light);B(11,30,42,22,black);
 if(k=='m'){B(27,32,10,18,col);B(20,37,24,8,col)}
 if(k=='a')for(let x=16;x<50;x+=9)B(x,34,5,14,col);
 if(k=='k'){B(13,32,38,18,col);B(13,36,38,5,black);B(41,44,6,4,white)}
});
let x,y,ang,objs,hp,ammo,reserve,key,kills,total,mode,reload,shot,hurt,bob,mouse,notice,ttl,hit,ac;
const keys=new Set();
function reset(){
 map=generate();objs=[];map.forEach((s,j)=>[...s].forEach((k,i)=>{
 if(k=='@'){x=i+.5;y=j+.5}
 if('eakm'.includes(k))objs.push({x:i+.5,y:j+.5,k,h:3,cool:1,flash:0})
 }));
 total=objs.filter(o=>o.k=='e').length;ang=-Math.PI/2;hp=100;ammo=16;reserve=64;key=mouse=false;
 kills=reload=shot=hurt=bob=ttl=hit=0;mode='ready';keys.clear()
}
reset();
function msg(s){notice=s;ttl=1.3}
// Same native-period score as the Z80 version. Schedule by the audio clock.
const bass=[906,906,762,1017,906,679,762,807],riff=[2,0,1,2,0,3,1,0,2,1,0,3,2,0,1,3],
 lead=[227,0,0,170,0,190,0,0,0,151,170,0,227,0,0,254,0,113,0,135,0,0,151,0,170,0,190,0,0,254,227,0];
let nextBeat=0,beat=0,muted=false;
function music(){
 if(!ac||muted||mode!='play')return;
 if(nextBeat<ac.currentTime)nextBeat=ac.currentTime;
 while(nextBeat<ac.currentTime+.08){
  const n=nextBeat,b=beat&15,r=bass[beat>>3],k=riff[b];
  function voice(period,type,volume,length,fall=1){
   const o=ac.createOscillator(),v=ac.createGain(),f=126000000/1126/period;
   o.type=type;o.frequency.setValueAtTime(f,n);o.frequency.exponentialRampToValueAtTime(f*fall,n+length);
   v.gain.setValueAtTime(.0001,n);v.gain.linearRampToValueAtTime(volume,n+.006);
   v.gain.exponentialRampToValueAtTime(.0001,n+length);o.connect(v).connect(ac.destination);
   o.start(n);o.stop(n+length)
  }
  if(k)voice(k==1?r/2:k==2?r:r*.75,'sawtooth',.052,.18);
  if((b&3)==2||b==7)voice(r/4,'square',.015,.09);
  if(!(b&3))voice(620,'sine',.18,.14,.4);
  if(beat>=16&&lead[beat&31])voice(lead[beat&31],'triangle',.055,.16);
  beat=(beat+1)&63;nextBeat+=.13
 }
}
function sound(f,d,noise=false){
 if(!ac||muted)return;
 const n=ac.currentTime,v=ac.createGain();let o;
 if(noise){o=ac.createBufferSource();const b=ac.createBuffer(1,ac.sampleRate*d,ac.sampleRate),a=b.getChannelData(0);for(let i=0;i<a.length;i++)a[i]=Math.random()*2-1;o.buffer=b}
 else{o=ac.createOscillator();o.type='triangle';o.frequency.value=f;o.frequency.exponentialRampToValueAtTime(f*.25,n+d)}
 v.gain.value=noise?.12:.32;v.gain.exponentialRampToValueAtTime(.001,n+d);o.connect(v).connect(ac.destination);o.start();o.stop(n+d)
}
function move(o,a,b){
 const free=(x,y)=>!wall(x-.2,y-.2)&&!wall(x+.2,y-.2)&&!wall(x-.2,y+.2)&&!wall(x+.2,y+.2);
 if(free(o.x+a,o.y))o.x+=a;if(free(o.x,o.y+b))o.y+=b
}
function load(){if(!reload&&ammo<16&&reserve){reload=.95;sound(390,.13)}}
function update(dt){
 if(mode!='play')return;
 const down=k=>+keys.has(k);
 ang+=(down('ArrowRight')-down('ArrowLeft'))*dt*2.45;
 let a=down('KeyW')-down('KeyS'),b=down('KeyD')-down('KeyA'),v=dt*(down('ShiftLeft')?4.7:3)/Math.max(1,dist(a,b)),p={x,y},dx=cos(ang),dy=sin(ang);
 move(p,(a*dx-b*dy)*v,(a*dy+b*dx)*v);x=p.x;y=p.y;if(a||b)bob+=v*4;
 shot-=dt;hurt-=dt;ttl-=dt;hit-=dt;
 if(reload>0&&(reload-=dt)<=0){let n=Math.min(reserve,16-ammo);reserve-=n;ammo+=n;sound(610,.1)}
 if(down('KeyR'))load();
 if((mouse||down('Space'))&&shot<=0&&reload<=0){
 if(!ammo&&reserve)load();else{
 const melee=!ammo;if(!melee)ammo--;else msg('MELEE');shot=melee?.4:.15;sound(170,.17);sound(0,.11,true);
 let best=Math.min(melee?1.7:99,cast(x,y,dx,dy).d),target;
 for(const o of objs)if(o.k=='e'&&o.h){
 let u=o.x-x,v=o.y-y,z=u*dx+v*dy;if(z>0&&z<best&&abs(u*dy-v*dx)<.34){target=o;best=z}
 }
 if(target){target.flash=.09;hit=.11;if(!--target.h){kills++;sound(92,.38)}}
 }}
 for(const o of objs){
 if(!o.h)continue;
 let u=x-o.x,v=y-o.y,d=dist(u,v);
 if(o.k!='e'){
 if(d<.55){
 if(o.k=='m'){if(hp==100)continue;hp=Math.min(100,hp+40);msg('+40 HP')}
 if(o.k=='k'){key=true;msg('ACCESS GRANTED')}
 if(o.k=='a'){reserve+=32;msg('+32 AMMO')}
 o.h=0;sound(1050,.25)
 }continue}
 o.flash-=dt;
 if(d>.001&&d<8&&cast(o.x,o.y,u/d,v/d).d>=d){
 if(d>1.5)move(o,u/d*dt*.76,v/d*dt*.76);
 o.cool-=dt;
 if(o.cool<0){o.cool=1.9;hp=Math.max(0,hp-8);hurt=.31;sound(1460,.16);sound(80,.24);if(!hp){mode='lost';return}}
 }else o.cool=Math.max(.65,o.cool)
 }
 if(dist(x-19.5,y-1.5)<1.15){if(key)mode='won';else msg('LOCKED')}
}
function box(x,y,w,h,col){g.fillStyle=col;g.fillRect(x|0,y|0,w|0,h|0)}
function text(s,x,y,col=white,n=10){g.fillStyle=col;g.font='bold '+n+'px monospace';g.fillText(s,x,y)}
function scene(){
 const dx=cos(ang),dy=sin(ang);
 for(let j=0;j<135;j++){
 const d=F*.5/(135-j),k=Math.min(.93,1.24/(1+d*.42));
 let u=x+d*(dx+dy*240/F),v=y+d*(dy-dx*240/F);
 for(let i=0;i<W;i++,u-=d*dy/F,v+=d*dx/F){
 let q=(floor(u*64)&63)+((floor(v*64)&63)<<6);
 pix[j*W+i]=shade(textures[3][q],k);
 pix[(269-j)*W+i]=shade(textures[2][q],k)
 }}
 for(let i=0;i<W;i++){
 const q=(i-240)/F,{d,i:a,j:b,h,t}=cast(x,y,dx-dy*q,dy+dx*q);
 depth[i]=d;
 const height=F/d,top=135-height*.5,
 tex=textures[map[b][a]=='X'?key?5:4:(a*7+b*11)%3==0?1:0],
 k=Math.min(1,1.53/(1+.32*d))*(h?.72:1);
 for(let j=Math.max(0,Math.ceil(top));j<Math.min(270,top+height);j++)
 pix[j*W+i]=shade(tex[(floor(t*64)&63)+floor((j-top)*64/height)*64],k)
 }
 g.putImageData(frame,0,0);
 for(const o of objs)o.z=(o.x-x)*dx+(o.y-y)*dy;
 for(const o of objs.sort((a,b)=>b.z-a.z)){
 if(o.z<.12||!o.h)continue;
 const f=F/o.z,w=f*(o.k=='e'?.89:.39),l=240+f*((o.y-y)*dx-(o.x-x)*dy)-w/2,
 top=135+f*.5-w+(o.k=='e'?sin(o.cool*12)*w*.022:0);
 if(l>W||l+w<0)continue;
 g.filter=o.flash>0?'brightness(3)':o.k=='e'&&o.cool<.32?'sepia(1) saturate(6)':'none';
 for(let i=Math.max(0,Math.ceil(l));i<Math.min(W,l+w);i++)
 if(depth[i]>o.z)g.drawImage(icons[o.k],floor((i-l)*64/w),0,1,64,i,top,1,w);
 g.filter='none'
 }
}
function weapon(){
 g.save();g.translate(240+Math.round(sin(bob)*4),184+Math.round(3*cos(bob*2)+Math.max(0,shot)*48+(reload>0?sin(reload*Math.PI/.95)*66:0)));
 if(shot>.085){
 for(let i=0;i<22;i++){let n=4+Math.random()*27;box((Math.random()-.5)*30,-n,5,n,orange)}
 box(-8,-18,16,23,'#ffcf41');box(-4,-21,8,24,white)
 }
 function trapezoid(y,h,a,b,col){for(let i=0;i<h;i++){let r=a+(b-a)*i/h;box(-r,y+i,2*r,1,col)}}
 trapezoid(40,65,30,96,black);trapezoid(46,52,34,87,'#54312c');
 trapezoid(0,96,15,57,black);trapezoid(3,78,13,46,steel);
 trapezoid(5,76,9,37,'#23303e');trapezoid(7,74,6,24,black);
 for(let i=0;i<6;i++){let r=11+i*3;box(-r,11+i*6,r*2,3,'#485665');box(-r,11+i*6,r*2,1,light)}
 for(let s of [-1,1]){
 box(s*12-3,-3,6,14,black);box(s*12-1,0,2,6,blue);
 for(let j=0;j<28;j++){let a=s*(24+j*.58);box(a-7,32+j,14,1,black);box(a-5,32+j,10,1,j<4?'#ffc280':orange)}
 }
 box(-26,42,52,43,black);box(-23,45,46,36,steel);box(-21,47,42,32,'#27313c');box(-17,50,34,19,black);
 text(String(ammo).padStart(2,'0'),-10,65,ammo?blue:orange,16);
 g.restore()
}
function hud(){
 weapon();
 if(hurt>0)box(0,0,W,H,'rgba(255,31,0,'+hurt+')');
 for(let s of [-1,1]){box(240+s*6-2,135,5,1,hit>0?orange:white);box(240,135+s*6-2,1,5,hit>0?orange:white)}
 box(8,8,69,69,'#070d16da');
 map.forEach((row,j)=>[...row].forEach((m,i)=>{if(wall(i,j))box(11+i*3,11+j*3,3,3,m=='X'?blue:'#475663')}));
 if(!key)box(68,65,3,3,orange);
 g.save();g.beginPath();g.rect(8,8,69,69);g.clip();g.translate(11+3*x,11+3*y);
 const fan=Math.atan(240/F);
 g.beginPath();g.moveTo(0,0);g.arc(0,0,12,ang-fan,ang+fan);g.closePath();
 g.fillStyle='#24dbf099';g.fill();g.strokeStyle=blue;g.lineWidth=.6;g.stroke();
 g.beginPath();g.moveTo(0,0);g.lineTo(12*cos(ang),12*sin(ang));g.stroke();g.restore();
 box(10+x*3,10+y*3,3,3,white);
 for(const a of [8,359]){box(a,232,113,30,'#070e16ec');box(a,232,3,30,a==8?blue:orange)}
 text('+',16,253,blue,19);text(hp,33,253,white,18);
 for(let i=0;i<10;i++)box(72+i*4,242,3,11,hp>10*i?blue:steel);
 text('MAG',369,251,orange);text(ammo,394,253,white,18);text('/ '+reserve,425,252,light,12);
 if(ttl>0||reload>0){g.textAlign='center';text(reload>0?'RELOADING':notice,240,166,blue);g.textAlign='left'}
 if(mode!='play'){
 let title={ready:'S L A G',lost:'SIGNAL LOST',won:'EXTRACTED',pause:'PAUSED'}[mode];
 box(123,20,234,61,'#060b13e6');box(123,20,3,61,orange);
 g.textAlign='center';text(title,240,54,white,28);text(mode=='ready'?'01   /   FOUNDRY     +     CLICK TO DEPLOY':mode=='pause'?'CLICK TO RESUME':'CLICK TO RESTART',240,70,orange,9);g.textAlign='left'
 }
 document.querySelector('#task').textContent=key?'前往东北角青色出口':'取回东南角橙色门卡';
 document.querySelector('#count').textContent='巡逻机  '+kills+' / '+total
}
function start(){
 if(mode=='lost'||mode=='won')reset();
 mode='play';if(!ac&&window.AudioContext)ac=new AudioContext();
}
function pause(){if(mode=='play')mode='pause';keys.clear();mouse=false}
c.onmousedown=e=>{if(e.button)return;if(mode!='play')start();else mouse=true;c.requestPointerLock?.()};
window.onmouseup=()=>mouse=false;
document.onmousemove=e=>{if(mode=='play'&&document.pointerLockElement===c)ang+=e.movementX*.0026};
document.onpointerlockchange=()=>{if(!document.pointerLockElement)pause()};
window.onblur=pause;
window.onkeydown=e=>{
 if(e.code=='Space'||e.code.startsWith('Arrow'))e.preventDefault();
 if(e.repeat)return;
 if(e.code=='KeyB'){muted=!muted;msg(muted?'MUTED':'AUDIO ON');return}
 if(e.code=='KeyN'){reset();start();return}
 if(e.code=='KeyF'){if(document.fullscreenElement)document.exitFullscreen();else document.querySelector('main').requestFullscreen();return}
 if(e.code=='KeyP'){if(mode=='play')pause();else if(mode=='pause')start();return}
 if(mode!='play'&&['Space','Enter'].includes(e.code))start();
 keys.add(e.code)
};
window.onkeyup=e=>keys.delete(e.code);
let last=0;
function tick(now){update(Math.min(.05,(now-last)/1000));last=now;music();scene();hud();requestAnimationFrame(tick)}
requestAnimationFrame(tick)
;
