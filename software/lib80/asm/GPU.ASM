; C80 ABI GPU2 gateway for lib80 GPU.C.
; Caller cleanup; IX/IY and alternate registers preserved.
; Reserve FIFO room before pushing any FPGA draw command.
; Exported C80 symbols (hex-encoded names) so GPU.C is a separate object.
PUBLIC gpu_sys_init
PUBLIC gpu_sys_shutdown
PUBLIC gpu_sys_present
PUBLIC gpu_sys_command
PUBLIC gpu_sys_stream
        INCLUDE "/LIB80/ASM/GPU.INC"

; ------------------------------------------------------------------
; C80 ABI export table.
; C80 mangles an external C name 'name' to 'C'+hex(name); these are
; the only mangled names in this file.  Real code uses readable names.
; ------------------------------------------------------------------
PUBLIC C6770755F7379735F696E6974          ; C name: gpu_sys_init
C6770755F7379735F696E6974:
        JP gpu_sys_init
PUBLIC C6770755F7379735F73687574646F776E          ; C name: gpu_sys_shutdown
C6770755F7379735F73687574646F776E:
        JP gpu_sys_shutdown
PUBLIC C6770755F7379735F70726573656E74          ; C name: gpu_sys_present
C6770755F7379735F70726573656E74:
        JP gpu_sys_present
PUBLIC C6770755F7379735F636F6D6D616E64          ; C name: gpu_sys_command
C6770755F7379735F636F6D6D616E64:
        JP gpu_sys_command
PUBLIC C6770755F7379735F73747265616D          ; C name: gpu_sys_stream
C6770755F7379735F73747265616D:
        JP gpu_sys_stream
