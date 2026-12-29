/* lib80 filesystem wrappers. The kernel keeps one read handle and one write
 * handle; paths are resolved against the current working directory unless
 * they begin with '/'. */

extern int l80_syscall(int, int, int, int);

int fs_getcwd(void)
{
    return l80_syscall(36, 0, 0, 0);
}

int fs_open_read(char *path)
{
    int cwd;
    cwd = l80_syscall(36, 0, 0, 0);
    return l80_syscall(6, (int)path, cwd, 0);
}

int fs_create_write(char *path)
{
    int cwd;
    cwd = l80_syscall(36, 0, 0, 0);
    return l80_syscall(12, (int)path, cwd, 0);
}

int fs_read(char *buffer, unsigned int count)
{
    return l80_syscall(7, (int)buffer, 0, count);
}

int fs_write(char *buffer, unsigned int count)
{
    return l80_syscall(13, (int)buffer, 0, count);
}

int fs_close_read(void)
{
    return l80_syscall(8, 0, 0, 0);
}

int fs_close_write(void)
{
    return l80_syscall(14, 0, 0, 0);
}

int fs_abort_write(void)
{
    return l80_syscall(15, 0, 0, 0);
}

int fs_delete(char *path)
{
    int cwd;
    cwd = l80_syscall(36, 0, 0, 0);
    return l80_syscall(16, (int)path, cwd, 0);
}

int fs_args(char *buffer, unsigned int capacity)
{
    return l80_syscall(37, (int)buffer, 0, capacity);
}
