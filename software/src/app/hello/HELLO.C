/* lib80 hello example.
 * C80 has no string literals, so the message is filled with numeric ASCII. */

#include "/LIB80/INCLUDE/STDIO.H"

char message[18];

int main(void)
{
    int status;
    message[0] = 72;   /* H */
    message[1] = 101;  /* e */
    message[2] = 108;  /* l */
    message[3] = 108;  /* l */
    message[4] = 111;  /* o */
    message[5] = 32;   /*   */
    message[6] = 102;  /* f */
    message[7] = 114;  /* r */
    message[8] = 111;  /* o */
    message[9] = 109;  /* m */
    message[10] = 32;  /*   */
    message[11] = 108; /* l */
    message[12] = 105; /* i */
    message[13] = 98;  /* b */
    message[14] = 56;  /* 8 */
    message[15] = 48;  /* 0 */
    message[16] = 33;  /* ! */
    message[17] = 0;
    status = puts(message);
    status = putchar(10);
    status = print_int(6 * 7);
    status = putchar(10);
    return 0;
}
