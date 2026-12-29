#ifndef LIB80_FS_H
#define LIB80_FS_H 1

/* Sequential single-handle filesystem API over the kernel FS services.
 * Paths are FAT16 8.3, relative to the current working directory unless they
 * start with '/'. The kernel keeps one read handle and one write handle. */
extern int fs_open_read(char *);
extern int fs_create_write(char *);
extern int fs_read(char *, unsigned int);
extern int fs_write(char *, unsigned int);
extern int fs_close_read(void);
extern int fs_close_write(void);
extern int fs_abort_write(void);
extern int fs_delete(char *);
extern int fs_getcwd(void);
extern int fs_args(char *, unsigned int);

#endif
