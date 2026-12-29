/* Build with software/script/build_host.py. Run from the Z80 Shell. */
#include "/LIB80/INCLUDE/STDIO.H"
extern int h_in(unsigned int) __z88dk_fastcall;
extern int h_out(unsigned int) __z88dk_fastcall;

static void stop(void)
{
    h_out(0x4a1f);
    while (h_in(0x4a) & 1) {}
    h_out(0x489f);
    h_out(0x48bf);
    h_out(0x48df);
    h_out(0x48ff);
}

static void play(char *name, int command)
{
    int i;
    stop();
    if (!(h_in(0x4a) & 8)) {
        puts("TF not ready");
        return;
    }
    for (i=0; i<11; ++i) h_out(0x4b00 | name[i]);
    h_out(0x4a00 | command);
}

int main(void)
{
    int key, s;
    puts("1 RGB332  2 movie  3 music  4 chord+noise  5 RGB565  s stop  q exit");
    while (1) {
        key = getchar();
        if (key == 'q') { stop(); return 0; }
        if (key == 's') {
            stop();
            s = h_in(0x4d);
            if (s & 128) {
                if (s & 64) puts("Frame check: MISMATCH");
                else puts("Frame check: OK");
            } else puts("Frame check: no data");
        }
        if (key == '1') play("PHOTO   RGB",16);
        if (key == '5') play("PHOTO   565",19);
        if (key == '2') play("MOVIE   AV ",17);
        if (key == '3') play("MUSIC   PCM",18);
        if (key == '4') {
            /* C4 E4 G4, plus quieter white noise. Keep PCM running. */
            h_out(0x488c); h_out(0x491a); /* 428 */
            h_out(0x48a3); h_out(0x4915); /* 339 */
            h_out(0x48cd); h_out(0x4911); /* 285 */
            h_out(0x48e5);
            h_out(0x489a); h_out(0x48bb);
            h_out(0x48db); h_out(0x48fe);
        }
        s = h_in(0x4a);
        if (s & 4) puts("Media error");
        if (s & 32) puts("Audio underrun");
    }
}
