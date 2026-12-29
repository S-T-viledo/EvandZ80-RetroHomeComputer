#ifndef LIB80_Z8_H
#define LIB80_Z8_H 1

/* Kernel service numbers (stable V1 RST 08h ABI). */
#define SYS_PUTC            0
#define SYS_PUTS            1
#define SYS_GETC            2
#define SYS_TICKS           3
#define SYS_FS_MOUNT_INFO   5
#define SYS_FS_OPEN_READ    6
#define SYS_FS_READ         7
#define SYS_FS_CLOSE        8
#define SYS_FS_OPENDIR      9
#define SYS_FS_READDIR      10
#define SYS_FS_RESOLVE_DIR  11
#define SYS_FS_CREATE_WRITE 12
#define SYS_FS_WRITE        13
#define SYS_FS_CLOSE_WRITE  14
#define SYS_FS_ABORT_WRITE  15
#define SYS_FS_DELETE       16
#define SYS_FS_RENAME       17
#define SYS_FS_MKDIR        18
#define SYS_FS_RMDIR        19
#define SYS_CONSOLE_CLEAR   29
#define SYS_APP_EXEC        31
#define SYS_APP_EXIT        32
#define SYS_APP_GET_ARGS    37
#define SYS_FS_GET_CWD      36
#define SYS_APP_EXIT_STATUS 41

#define SYS_CONSOLE_PUTC         0
#define SYS_CONSOLE_PUTS         1
#define SYS_CONSOLE_GETC         2
#define SYS_GET_TICKS            3
#define SYS_GET_KBD_ERRORS       4
#define SYS_FS_IO_DIAGNOSTIC     20
#define SYS_CF_WRITE_DIAG        21
#define SYS_GPU_GET_STATE        22
#define SYS_GPU_INIT             23
#define SYS_GPU_CLEAR            24
#define SYS_GPU_SET_CURSOR       25
#define SYS_GPU_SET_STYLE        26
#define SYS_GPU_PUTC             27
#define SYS_GPU_WRITE            28
#define SYS_CF_FAT_DIAG          30
#define SYS_CONSOLE_POLL         33
#define SYS_DEBUG_PUTC           34
#define SYS_GPU_CONSOLE_RESET    35
#define SYS_SERIAL_POLL          38
#define SYS_SERIAL_PUTC          39
#define SYS_SOFT_RESET           40
#define SYS_GPU2_CMD             42
#define SYS_GPU2_STATUS          43
#define SYS_GPU2_WAIT_IDLE       44
#define SYS_GPU2_PAGE_FLIP       45
#define SYS_GPU2_MODE            46
#define SYS_MOUSE_OPEN           47
#define SYS_MOUSE_POLL           48
#define SYS_MOUSE_CLOSE          49
#include "/LIB80/INCLUDE/TIME.H"

/* Common error codes returned by services in the carry/A error form. */
#define LIB80_OK          0
#define LIB80_EIO         0x22
#define LIB80_ENOTFOUND   0x20
#define LIB80_EEXISTS     0x29
#define LIB80_ENOSPC      0x28

/* The single assembly bridge. Returns the service's HL result, or 0xFFFF
 * when the service reports an error (carry set).  Argument mapping:
 *   a -> HL, b -> DE, c -> BC, service -> A, then RST 08h. */
extern int l80_syscall(int, int, int, int);

#endif
