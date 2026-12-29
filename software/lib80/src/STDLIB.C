/* lib80 process/stdlib helpers. */

extern int l80_syscall(int, int, int, int);

int exit(int status)
{
    int result;
    result = l80_syscall(41, 0, status, 0);
    while (1) {
    }
    return 0;
}

int abs(int value)
{
    if (value < 0) {
        return 0 - value;
    }
    return value;
}
