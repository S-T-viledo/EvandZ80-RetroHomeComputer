/* lib80 console output. All output goes through the kernel console service,
 * which mirrors to VGA text and serial. */

extern int l80_syscall(int, int, int, int);

int putchar(int value)
{
    int result;
    result = l80_syscall(0, 0, value, 0);
    return value;
}

int puts(char *text)
{
    int result;
    result = l80_syscall(1, (int)text, 0, 0);
    return 0;
}

int getchar(void)
{
    int result;
    result = l80_syscall(2, 0, 0, 0);
    return result & 255;
}

int print_uint(unsigned int value)
{
    char digits[6];
    int count;
    int result;
    unsigned int rest;
    if (value == 0) {
        result = putchar(48);
        return 0;
    }
    count = 0;
    rest = value;
    while (rest != 0) {
        digits[count] = 48 + (rest % 10);
        rest = rest / 10;
        count = count + 1;
    }
    while (count != 0) {
        count = count - 1;
        result = putchar(digits[count]);
    }
    return 0;
}

int print_int(int value)
{
    unsigned int magnitude;
    int result;
    if (value < 0) {
        result = putchar(45);
        magnitude = 0 - value;
    } else {
        magnitude = value;
    }
    return print_uint(magnitude);
}
