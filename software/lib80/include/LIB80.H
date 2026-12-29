#ifndef LIB80_H
#define LIB80_H 1

/* lib80 index header.
 *
 * C80 has a 32-entry function table per translation unit, so do NOT include
 * every lib80 header at once in a large program. Include only the headers the
 * file uses:
 *   Z8.H       syscall numbers + l80_syscall bridge
 *   STRING.H   memcpy/memmove/memset/strlen/strcpy/strncpy/strcat/strcmp/memcmp
 *   MEMORY.H   malloc/free/l80_heap_*
 *   STDIO.H    putchar/puts/getchar/print_int/print_uint
 *   FS.H       fs_open_read/fs_create_write/fs_read/fs_write/fs_close_* ...
 *   STDLIB.H   exit/abs
 *   GPU.H      Tang Nano GPU2 2D drawing API (include only for graphics)
 *   MESH.H     mesh upload, matrix and drawing (GFXPLUS + GPUDRV)
 *   TIME.H     l80_ticks and l80_key (DEVICE)
 *   MOUSE.H    PS/2 mouse (DEVICE)
 *   PSG.H      synthesizer (DEVICE)
 *   FLOAT.H    fabs/fsqrt/print_float (include only for floats)
 *
 * Typical file:  #include "/LIB80/INCLUDE/STDIO.H"
 */

#endif
