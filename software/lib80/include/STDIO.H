#ifndef LIB80_STDIO_H
#define LIB80_STDIO_H 1

/* Byte-oriented console I/O. putchar/puts/getchar map to the kernel console
 * (VGA mirror + serial). print_int/print_uint emit decimal without stdio. */
extern int putchar(int);
extern int puts(char *);
extern int getchar(void);
extern int print_int(int);
extern int print_uint(unsigned int);

#endif
