#ifndef LIB80_STRING_H
#define LIB80_STRING_H 1

extern char *memcpy(char *, char *, unsigned int);
extern char *memmove(char *, char *, unsigned int);
extern char *memset(char *, int, unsigned int);
extern unsigned int strlen(char *);
extern char *strcpy(char *, char *);
extern char *strncpy(char *, char *, unsigned int);
extern char *strcat(char *, char *);
extern int strcmp(char *, char *);
extern int memcmp(char *, char *, unsigned int);

#endif
