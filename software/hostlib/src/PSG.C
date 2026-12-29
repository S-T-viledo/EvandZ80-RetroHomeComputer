#include "/LIB80/INCLUDE/PSG.H"
extern int h_out(unsigned int) __z88dk_fastcall;
int psg_shape(int channel,int attenuation,int shape)
{
    if((unsigned int)channel>7 || channel==3 || (unsigned int)attenuation>15 ||
       (unsigned int)shape>16) return 112;
    if(channel>=4) h_out(0x49f9);
    h_out(0x4890 | ((channel&3)<<5) | attenuation);
    h_out(0x49a0 | shape);
    if(channel>=4) h_out(0x49f8);
    return 0;
}

int psg_period(int channel,int period)
{
    if((unsigned int)channel>7 || channel==3 || (unsigned int)period>1023) return 112;
    if(channel>=4) h_out(0x49f9);
    h_out(0x4880 | ((channel&3)<<5) | (period&15));
    h_out(0x4900 | (period>>4));
    if(channel>=4) h_out(0x49f8);
    return 0;
}

void psg_silence(void)
{
    int i;
    h_out(0x49f8);
    h_out(0x48ff);
    for(i=0;i<8;++i) if(i!=3) {
        psg_shape(i,15,0);
        psg_period(i,0);
    }
}
