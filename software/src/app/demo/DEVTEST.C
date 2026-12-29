#include "/LIB80/INCLUDE/PSG.H"
#include "/LIB80/INCLUDE/MOUSE.H"
#include "/LIB80/INCLUDE/MESH.H"
#include "/LIB80/INCLUDE/TIME.H"

int devices(void)
{
    int s;
    unsigned int t;
    unsigned int now;
    s = mouse_open();
    s = mesh_zclear();
    s = psg_period(4,254);
    s = psg_shape(4,8,16);
    s = psg_noise(5,12);
    t = l80_ticks();
    now = t;
    while (now - t < 50) {
        s = mouse_poll();
        if (mouse_press != 0) { s = psg_silence(); }
        now = l80_ticks();
    }
    s = mouse_close();
    s = psg_silence();
    return s;
}
