; Stable error numbers. 00h means success; ROM/boot errors occupy 01h-1Fh.

ERR_OK                  equ 0x00
ERR_CF_TIMEOUT          equ 0x01
ERR_CF_STATUS           equ 0x02
ERR_MBR_SIGNATURE       equ 0x03
ERR_MBR_NO_FAT16        equ 0x04
ERR_VBR_SIGNATURE       equ 0x05
ERR_BPB_SECTOR_SIZE     equ 0x06
ERR_BPB_CLUSTER_SIZE    equ 0x07
ERR_BPB_RESERVED        equ 0x08
ERR_BPB_FAT_COUNT       equ 0x09
ERR_BPB_ROOT_ENTRIES    equ 0x0A
ERR_BPB_FAT_SIZE        equ 0x0B
ERR_BPB_TOTAL_SECTORS   equ 0x0C
ERR_RAM_TEST            equ 0x0D
ERR_OS_NOT_FOUND        equ 0x0E
ERR_OS_BAD_ENTRY        equ 0x0F
ERR_OS_HEADER           equ 0x10
ERR_OS_FILE_SIZE        equ 0x11
ERR_OS_LOAD_RANGE       equ 0x12
ERR_OS_FAT_CHAIN        equ 0x13
ERR_OS_CRC              equ 0x14
ERR_ROM_TRAMPOLINE      equ 0x15

; Reserved runtime ranges.
ERR_FS_BASE             equ 0x20
ERR_FS_NOT_FOUND        equ 0x20
ERR_FS_NOT_DIR          equ 0x21
ERR_FS_IO               equ 0x22
ERR_FS_NAME_INVALID     equ 0x23
ERR_FS_EOF              equ 0x24
ERR_FS_BAD_CLUSTER      equ 0x25
ERR_FS_NOT_OPEN         equ 0x26
ERR_FS_TOO_LARGE        equ 0x27
ERR_FS_NO_SPACE         equ 0x28
ERR_FS_EXISTS           equ 0x29
ERR_FS_DIR_NOT_EMPTY    equ 0x2A
ERR_FS_READ_ONLY        equ 0x2B
ERR_FS_DIFFERENT_DIR    equ 0x2C
ERR_CF_DIAG_READ        equ 0x2D
ERR_CF_DIAG_WRITE       equ 0x2E
ERR_CF_DIAG_VERIFY      equ 0x2F
ERR_CF_DIAG_RESTORE     equ 0x30
ERR_CF_DIAG_RESTORE_CMP equ 0x31
ERR_SHELL_BASE          equ 0x40
; Optional GPU driver errors. The OS continues booting when the GPU is absent.
ERR_GPU_NOT_PRESENT     equ 0x50
ERR_GPU_TIMEOUT         equ 0x51
ERR_GPU_INTERFACE       equ 0x52
ERR_GPU_FAULT           equ 0x53
ERR_GPU_PROTOCOL        equ 0x54
ERR_GPU_ROOM            equ 0x55        ; command FIFO lacks FREE_HI headroom
ERR_APP_BASE            equ 0x60
; Application exec errors (SYS_APP_EXEC). Appended with the Milestone 7 ABI
; extension; numbers follow the reserved ERR_APP_BASE range and are frozen
; once any CF-resident application depends on them.
ERR_APP_HEADER          equ 0x60
ERR_APP_TOO_LARGE       equ 0x61
ERR_APP_FILE_SIZE       equ 0x62
ERR_APP_CRC             equ 0x63
ERR_APP_ACTIVE          equ 0x64
