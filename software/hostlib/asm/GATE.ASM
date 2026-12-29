; Host-side low-level gate for lib80h (z88dk/sccz80 ABI).
; Fastcall convention: argument/result in HL.  IX/IY and alternate registers
; are preserved by the kernel; never use EXX (the PS/2 ISR owns alt HL).
        section code_clib
        public _h_sys, _h_in, _h_out, _h_gpu_cmd_raw, _h_exit
        extern _h_a, _h_b, _h_c, _h_cmd_params

; Directory iteration needs to distinguish end of directory from an I/O error.
        public _h_readdir
_h_readdir:
        ld      a,10
        rst     0x08
        ld      hl,0
        ret     nc
        ld      l,a
        ret

; int h_sys(service): a/b/c taken from globals, result in HL (0xFFFF on error)
_h_sys:
        ld      a,l
        ld      hl,(_h_a)
        ld      de,(_h_b)
        ld      bc,(_h_c)
        rst     0x08
        ret     nc
        ld      hl,0xFFFF
        ret

; int h_gpu_cmd_raw(op<<8|words): params pointer from _h_cmd_params
_h_gpu_cmd_raw:
        ld      b,h
        ld      c,l
        ld      hl,(_h_cmd_params)
        ld      a,42
        rst     0x08
        jr      c,hgc_fail
        ld      hl,0
        ret
hgc_fail:
        ld      l,a
        ld      h,0
        ret

; int h_in(port): read I/O port in L, result in HL
_h_in:
        ld      c,l
        in      a,(c)
        ld      l,a
        ld      h,0
        ret

; int h_out(port<<8|value): write I/O port
_h_out:
        ld      c,h
        ld      a,l
        out     (c),a
        ld      hl,0
        ret

; void h_exit(status): SYS_APP_EXIT_STATUS then halt loop
_h_exit:
        ld      e,l
        ld      a,41
        rst     0x08
h_exit_loop:
        jp      h_exit_loop
