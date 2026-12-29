; Stable V1 memory and binary ABI contract.

LOW_VECTOR_BASE         equ 0x0000
LOW_VECTOR_END          equ 0x0100
SHELL_ENTRY             equ 0x0100
SHELL_END               equ 0x1000

; The kernel and Shell run on a stack that grows down from KERNEL_STACK_TOP;
; their suspended frames (~0xCFxx when Shell calls SYS_APP_EXEC) must never be
; overwritten. The application gets its own stack window BELOW that region:
; SYS_APP_EXEC switches to APP_STACK_TOP and app frames grow down from there.
; Sharing one window was the cause of the exit freeze: app frames clobbered
; the saved Shell return address, and SYS_APP_EXIT's RET jumped into garbage.
APP_LOAD_BASE           equ 0x1000
APP_LOAD_LIMIT          equ 0xC400     ; exclusive end: apps use 1000h-C3FFh
APP_STACK_BASE          equ 0xC400
APP_STACK_TOP           equ 0xC800     ; app stack grows down from here (1 KiB)
KERNEL_STACK_TOP        equ 0xD000     ; kernel/Shell stack grows down from here

KERNEL_BASE             equ 0xD000
KERNEL_SYSCALL_GATE     equ 0xD008
KERNEL_IMAGE_LIMIT      equ 0xFB00     ; reserve FB00h-FFFFh for runtime state
KERNEL_RUNTIME_BASE     equ 0xFB00
KERNEL_TOP              equ 0x10000

; A selects a V1 kernel service before RST 08h. This follows the frozen V1 ABI:
; HL/DE/BC are arguments, Carry+A report status, and IX/IY are preserved.
SYS_CONSOLE_PUTC        equ 0          ; E=ASCII
SYS_CONSOLE_PUTS        equ 1          ; HL=zero-terminated string
SYS_CONSOLE_GETC        equ 2          ; returns L=ASCII
SYS_GET_TICKS           equ 3          ; DE=destination for four LE bytes
SYS_GET_KBD_ERRORS      equ 4          ; returns HL=16-bit count
SYS_FS_MOUNT_INFO       equ 5          ; HL=destination for 16-byte info
SYS_FS_OPEN_READ        equ 6          ; HL=path, DE=start directory cluster
SYS_FS_READ             equ 7          ; HL=buffer, BC=count; returns HL=count
SYS_FS_CLOSE            equ 8
SYS_FS_OPENDIR          equ 9          ; HL=path, DE=start directory cluster
SYS_FS_READDIR          equ 10         ; HL=destination 32-byte directory entry
SYS_FS_RESOLVE_DIR      equ 11         ; HL=path, DE=start; returns HL=cluster
SYS_FS_CREATE_WRITE     equ 12         ; HL=path, DE=start directory cluster
SYS_FS_WRITE            equ 13         ; HL=source, BC=count; returns HL=count
SYS_FS_CLOSE_WRITE      equ 14         ; commit data and final directory entry
SYS_FS_ABORT_WRITE      equ 15         ; discard an uncommitted output file
SYS_FS_DELETE           equ 16         ; HL=path, DE=start directory cluster
SYS_FS_RENAME           equ 17         ; HL=old, DE=new, BC=start directory
SYS_FS_MKDIR            equ 18         ; HL=path, DE=start directory cluster
SYS_FS_RMDIR            equ 19         ; HL=path, DE=start directory cluster
SYS_FS_IO_DIAGNOSTIC    equ 20         ; HL=dest: phase,status,error,CF result
SYS_CF_WRITE_DIAG       equ 21         ; retired, returns carry
SYS_GPU_GET_STATE       equ 22         ; HL=dest: status,pending,column,row
SYS_GPU_INIT            equ 23         ; probe, cancel partial command, clear fault
SYS_GPU_CLEAR           equ 24         ; clear 80x30 cells using current style
SYS_GPU_SET_CURSOR      equ 25         ; D=column, E=row (FPGA clamps values)
SYS_GPU_SET_STYLE       equ 26         ; D=RGB332 fg, E=RGB332 bg, C=attributes
SYS_GPU_PUTC            equ 27         ; E=raw glyph byte; no CR/LF interpretation
SYS_GPU_WRITE           equ 28         ; HL=raw glyph bytes, BC=16-bit count
SYS_CONSOLE_CLEAR       equ 29         ; clear serial terminal and VGA console
SYS_CF_FAT_DIAG         equ 30         ; retired, returns carry
SYS_APP_EXEC            equ 31         ; HL=path, DE=start dir; load and run a Z8AP app
SYS_APP_EXIT            equ 32         ; end the running app, resume the caller after SYS_APP_EXEC
SYS_CONSOLE_POLL        equ 33         ; non-blocking: A=1,L=key ready, or A=0,L=0 queues empty
SYS_DEBUG_PUTC          equ 34         ; E=byte: serial console only, never the GPU mirror
SYS_GPU_CONSOLE_RESET   equ 35         ; VGA-only clear/style/cursor + console shadow reset
SYS_FS_GET_CWD           equ 36         ; HL=current app/Shell directory cluster
SYS_APP_GET_ARGS         equ 37         ; HL=dest, BC=capacity; copy RUN args
SYS_SERIAL_POLL          equ 38         ; A=1,L=raw SIO byte; A=0 when empty
SYS_SERIAL_PUTC          equ 39         ; E=raw SIO byte, serial only
SYS_SOFT_RESET           equ 40         ; restart the RAM Kernel at D000h
SYS_APP_EXIT_STATUS      equ 41         ; E=status, 0 success; return Carry+A to RUN
; Stage 11 GPU 2D engine extension (append-only; the plan's 35-40 GPU2
; reservation predates the ABI's growth to 41 and is superseded).
SYS_GPU2_CMD             equ 42         ; B=opcode, C=len_words, HL=param bytes
SYS_GPU2_STATUS          equ 43         ; returns H=free-words lo, L=47h status
SYS_GPU2_WAIT_IDLE       equ 44         ; B=deadline ticks (0 = poll once)
SYS_GPU2_PAGE_FLIP       equ 45         ; E=page 0/1; returns L=45h readback
SYS_GPU2_MODE            equ 46         ; E=mode 0 text/1 graphics; returns L=44h readback

SYS_MOUSE_OPEN           equ 47         ; reset, enter remote mode
SYS_MOUSE_POLL           equ 48         ; A=buttons B=flags HL=dx DE=dy
SYS_MOUSE_CLOSE          equ 49         ; release PIO, restore keyboard mask

FS_DIRENT_SIZE          equ 32
FS_INFO_SIZE            equ 16

RESET_VECTOR            equ 0x0000
SYSCALL_VECTOR          equ 0x0008
IM1_VECTOR              equ 0x0038
NMI_VECTOR              equ 0x0066

; OS.BIN and application file headers are not copied into executable memory.
; Their payload follows the 16-byte header and is loaded at the fixed base.
BIN_HEADER_SIZE         equ 16
BIN_FORMAT_VERSION      equ 1
