#ifndef C80_CORE
#define C80_CORE 1
/* C80 includes definitions once per translation unit. Native calls in SYS.ASM. */
/* itoa needs seven bytes: -32768 plus NUL. Returns characters, excludes NUL. */
int itoa(int value, char *destination) {
    unsigned int magnitude = value;
    unsigned int place = 10000;
    int position = 0;
    int started = 0;
    if (magnitude >= 32767 + 1) {
        destination[position] = 45;
        position = position + 1;
        magnitude = 0 - magnitude;
    }
    while (place != 0) {
        int digit = 0;
        while (magnitude >= place) {
            magnitude = magnitude - place;
            digit = digit + 1;
        }
        if (digit != 0) { started = 1; }
        if (place == 1) { started = 1; }
        if (started != 0) {
            destination[position] = digit + 48;
            position = position + 1;
        }
        if (place == 10000) { place = 1000; }
        else {
            if (place == 1000) { place = 100; }
            else {
                if (place == 100) { place = 10; }
                else {
                    if (place == 10) { place = 1; }
                    else { place = 0; }
                }
            }
        }
    }
    destination[position] = 0;
    return position;
}

int c80_print_int(int value) {
    char text[7];
    int length = itoa(value, text);
    int written = c80_write(text);
    return written;
}

int c80_newline(void) {
    int ignored = c80_putchar(13);
    ignored = c80_putchar(10);
    return 0;
}
#endif
