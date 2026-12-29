#ifndef LIB80_GAME_DATA_H
#define LIB80_GAME_DATA_H
extern int puts(char *);

/* Shell 1.x keeps the parsed line in its resident 0100h..0FFFh image.
 * SYS_APP_GET_ARGS returns only the tail, not argv[0]. Recognize the
 * 64-byte RUN line by its adjacent shell_args_ptr, without hardcoding a
 * particular Shell build's address or touching the suspended kernel. */
static void game_path(char *path, char *name)
{
    char *line, *arg;
    int n, i, dir;
    dir=0;
    for(line=(char *)0x100; line<(char *)0xfbf; line++){
        if((line[0]&223)!='R' || (line[1]&223)!='U' ||
           (line[2]&223)!='N' || line[3]) continue;
        arg=line+4;
        while(arg<line+64 && *arg==' ')arg++;
        if(arg!=*(char **)(line+64))continue;
        n=0;
        while(arg+n<line+64 && arg[n])n++;
        if(arg+n>=line+64 || n<4 || arg[n-3]!='.' ||
           (arg[n-2]&223)!='Z' || (arg[n-1]&223)!='E')continue;
        for(i=0;i<n;i++){
            if(arg[i]=='/')dir=i+1;
        }
        for(i=0;i<dir;i++)path[i]=arg[i];
        break;
    }
    /* A bare filename or a different launcher uses the inherited cwd. */
    while(*name)path[dir++]=*name++;
    path[dir]=0;
}

/* Consume the header before switching away from the text console. */
static int game_data_open(char *name, char *magic)
{
    char path[76],tag[4];
    game_path(path,name);
    if(fs_open_read(path)==-1){
        puts("Cannot open "); puts(path);
        puts("\r\nCopy the matching DAT next to the ZE file.\r\n");
        return 1;
    }
    if(fs_read(tag,4)==4 && tag[0]==magic[0] && tag[1]==magic[1]
       && tag[2]==magic[2] && tag[3]==magic[3])return 0;
    fs_close_read();
    puts("Wrong or unreadable "); puts(path);
    puts(" (expected "); puts(magic); puts(")\r\n");
    return 1;
}
#endif
