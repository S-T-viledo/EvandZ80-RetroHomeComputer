; Minimal ABI constants used by C80 and its includes.
;
; The full common/abi.inc defines 69 EQU symbols.  When ASM natively assembles
; C80.ASM, every EQU becomes a symbol-table record, and the symbol pool is the
; binding constraint for a source this large.  C80 only needs these thirteen
; values, so including this file instead of the whole ABI keeps the pool within
; its budget.  Values mirror common/abi.inc (stable V1 ABI).

APP_LOAD_BASE           equ 0x1000
SYS_CONSOLE_PUTC        equ 0
SYS_CONSOLE_PUTS        equ 1
SYS_FS_OPEN_READ        equ 6
SYS_FS_READ             equ 7
SYS_FS_CLOSE            equ 8
SYS_FS_CREATE_WRITE     equ 12
SYS_FS_WRITE            equ 13
SYS_FS_CLOSE_WRITE      equ 14
SYS_FS_ABORT_WRITE      equ 15
SYS_FS_GET_CWD          equ 36
SYS_APP_GET_ARGS        equ 37
SYS_APP_EXIT_STATUS     equ 41
