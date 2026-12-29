/* Host-side lib80 glue: expose the C80-style l80_syscall() interface by
 * staging arguments in globals and calling the fastcall gate. */

unsigned int h_a;
unsigned int h_b;
unsigned int h_c;
unsigned char *h_cmd_params;

extern int h_sys(unsigned int) __z88dk_fastcall;

int l80_syscall(int service, int a, int b, int c)
{
    h_a = a;
    h_b = b;
    h_c = c;
    return h_sys(service);
}
