/* lib80 application template.
 * Copy this folder to /SRC/APP/<NAME>, rename MAIN.C and LINK.LST, then run
 * /SH/BUILD-APP.SH (or the explicit commands in /DOC/PROGRAMMING.TXT). */

#include "/LIB80/INCLUDE/STDIO.H"

char message[3];

int main(void)
{
    int status;
    message[0] = 79;   /* O */
    message[1] = 75;   /* K */
    message[2] = 0;
    status = puts(message);
    status = putchar(10);
    return 0;
}
