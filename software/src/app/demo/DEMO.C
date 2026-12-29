/* lib80 GPU + float demo. Includes only the headers it uses. */

#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/STDIO.H"
#include "/LIB80/INCLUDE/FLOAT.H"
#include "/LIB80/SRC/FLOAT.C"

char message[7];

int fail(int status)
{
    int result;
    result = print_int(status);
    result = putchar(10);
    return 1;
}

int main(void)
{
    int status;
    double value;

    message[0] = 71;   /* G */
    message[1] = 80;   /* P */
    message[2] = 85;   /* U */
    message[3] = 32;   /*   */
    message[4] = 79;   /* O */
    message[5] = 75;   /* K */
    message[6] = 0;

    status = gpu_init();
    if (status != 0) { return fail(status); }
    status = gpu_clear(GPU_BLACK);
    if (status != 0) { return fail(status); }
    status = gpu_fill_rect(40, 40, 80, 40, GPU_CYAN);
    if (status != 0) { return fail(status); }
    status = gpu_rect(40, 100, 120, 60, GPU_YELLOW);
    if (status != 0) { return fail(status); }
    status = gpu_line(0, 0, 639, 479, GPU_RED);
    if (status != 0) { return fail(status); }
    status = gpu_text(40, 200, message, GPU_WHITE);
    if (status != 0) { return fail(status); }
    status = gpu_present();
    if (status != 0) { return fail(status); }
    status = gpu_shutdown();
    if (status != 0) { return fail(status); }

    status = puts(message);
    status = putchar(10);

    value = fsqrt(2.0);
    status = print_float(value, 4);
    status = putchar(10);
    status = print_float(1.5 + 2.25, 2);
    status = putchar(10);
    return 0;
}
