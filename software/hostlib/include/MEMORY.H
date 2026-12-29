#ifndef LIB80_MEMORY_H
#define LIB80_MEMORY_H 1

/* A small bump allocator over a static arena. free() is accepted for source
 * compatibility but does not reclaim; reset the arena for a fresh program
 * phase. The arena lives in the application BSS and is zeroed by the loader. */
#define LIB80_HEAP_SIZE 1024

extern char *malloc(unsigned int);
extern int free(char *);
extern char *l80_heap_base(void);
extern unsigned int l80_heap_used(void);
extern int l80_heap_reset(void);

#endif
