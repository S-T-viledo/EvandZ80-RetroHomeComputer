/* Host-side GPU2 driver for lib80h. Uses the same kernel services and FPGA
 * ports as the target driver, but is compiled by z88dk/sccz80 for fast host
 * builds. It is intentionally small: init/shutdown/present/command. */

extern int h_in(unsigned int) __z88dk_fastcall;
extern int h_out(unsigned int) __z88dk_fastcall;
extern int h_gpu_cmd_raw(unsigned int) __z88dk_fastcall;
extern int l80_syscall(int, int, int, int);
extern unsigned char *h_cmd_params;

static unsigned char gs_page;
static unsigned char gs_entered;

int gpu_sys_init(void)
{
    unsigned int i;
    if ((h_in(0x40) & 0x80) == 0) { return 83; }
    h_out(0x4703);                 /* FIFO control: flush */
    for (i = 0; i < 20000; i = i + 1) {
        if ((h_in(0x47) & 0x08) != 0) { break; }
    }
    h_out(0x4F00);                 /* V2 cursor upload pointer = 0 */
    if (l80_syscall(46, 0, 1, 0) == 0xFFFF) { return 81; }
    for (i = 0; i < 20000; i = i + 1) {
        if ((h_in(0x44) & 0x01) != 0) { break; }
    }
    for (i = 0; i < 20000; i = i + 1) {
        if ((h_in(0x45) & 0x02) == 0) { break; }
    }
    gs_page = (unsigned char)(h_in(0x45) & 0x01);
    gs_entered = 1;
    return 0;
}

int gpu_sys_shutdown(void)
{
    unsigned int i;
    if (!gs_entered) { return 0; }
    l80_syscall(44, 0, 0, 100 << 8);   /* WAIT_IDLE, B=100 */
    l80_syscall(46, 0, 0, 0);          /* text mode */
    for (i = 0; i < 20000; i = i + 1) {
        if ((h_in(0x44) & 0x01) == 0) { break; }
    }
    gs_entered = 0;
    l80_syscall(35, 0, 0, 0);          /* console reset */
    return 0;
}

int gpu_sys_present(void)
{
    unsigned int i;
    l80_syscall(44, 0, 0, 100 << 8);
    gs_page = (unsigned char)(gs_page ^ 1);
    l80_syscall(45, 0, gs_page, 0);    /* PAGE_FLIP E=page */
    for (i = 0; i < 20000; i = i + 1) {
        if ((h_in(0x45) & 0x03) == gs_page) { break; }
    }
    return 0;
}

int gpu_sys_command(int op, int words, char *params)
{
    int st;
    int tries;
    /* The kernel FIFO push (syscall 42) refuses with ERR_GPU_ROOM (0x55) when
       fewer than 256 words are free, and would otherwise DROP the command.
       A full-screen redraw (CLEAR + many CJK glyphs) easily outruns the
       engine on real hardware, which silently lost CLEAR / glyphs -> speckled
       backgrounds and missing glyphs.  Wait for the FIFO to drain and retry
       so every command is delivered. */
    for (tries = 0; tries < 4000; tries = tries + 1) {
        h_cmd_params = (unsigned char *)params;
        st = h_gpu_cmd_raw(((unsigned int)op << 8) | (words & 255));
        if (st == 0) { return 0; }
        if (st == 0x55) {                 /* ERR_GPU_ROOM: drain + retry */
            l80_syscall(44, 0, 0, 100 << 8);   /* WAIT_IDLE, B=100 */
            continue;
        }
        return st;                        /* real fault: give up */
    }
    return st;
}
