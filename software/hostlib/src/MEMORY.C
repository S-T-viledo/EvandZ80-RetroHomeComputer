/* lib80 bump allocator. The arena is application BSS, zeroed by the loader.
 * free() is a no-op; use l80_heap_reset() between independent phases. */

static char l80_heap[1024];
static unsigned int l80_heap_next;

char *l80_heap_base(void)
{
    return l80_heap;
}

unsigned int l80_heap_used(void)
{
    return l80_heap_next;
}

int l80_heap_reset(void)
{
    l80_heap_next = 0;
    return 0;
}

char *malloc(unsigned int bytes)
{
    char *result;
    unsigned int next;
    next = l80_heap_next + bytes;
    if (next > 1024) {
        return 0;
    }
    result = l80_heap + l80_heap_next;
    l80_heap_next = next;
    return result;
}

int free(char *block)
{
    if (block == 0) {
        return 0;
    }
    block = 0;
    return 0;
}
