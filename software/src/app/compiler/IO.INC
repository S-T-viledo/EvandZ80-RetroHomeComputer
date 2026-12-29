; Native tool I/O, using only the public V1 ABI. No alternate registers.
; ns_* state/buffers are supplied by the including application.
;
; Read byte: NC/A=byte, C/A=0 at EOF, C/A=error on failure.
; Write byte: A=byte -> NC success or C/A=error; preserves BC/DE/HL.
; Writes always fill a complete 512-byte kernel buffer. A final tail must
; be written ONLY after all input/path operations have finished.

ns_open_input:
        ld      hl, (ns_input_path)
        ld      de, (ns_cwd)
        ld      a, SYS_FS_OPEN_READ
        rst     0x08
        ret     c
        ld      a, 1
        ld      (ns_input_open), a
        ld      hl, 0
        ld      (ns_input_left), hl
        xor     a
        ret

ns_read_byte:
        ld      hl, (ns_input_left)
        ld      a, h
        or      l
        jr      nz, ns_read_buffered
        ld      hl, ns_input_buffer
        ld      bc, 512
        ld      a, SYS_FS_READ
        rst     0x08
        ret     c
        ld      a, h
        cp      2
        jr      c, ns_read_size_ok
        jr      nz, ns_read_bad_size
        ld      a, l
        or      a
        jr      nz, ns_read_bad_size
ns_read_size_ok:
        ld      (ns_input_left), hl
        ld      a, h
        or      l
        jr      z, ns_read_eof
        ld      hl, ns_input_buffer
        ld      (ns_input_ptr), hl
ns_read_buffered:
        ld      hl, (ns_input_left)
        dec     hl
        ld      (ns_input_left), hl
        ld      hl, (ns_input_ptr)
        ld      a, (hl)
        inc     hl
        ld      (ns_input_ptr), hl
        or      a                       ; NC, including a zero-valued byte
        ret
ns_read_eof:
        xor     a
        scf
        ret
ns_read_bad_size:
        ld      a, ERR_FS_IO
        scf
        ret

ns_close_input:
        ld      a, (ns_input_open)
        or      a
        ret     z
        ld      a, SYS_FS_CLOSE
        rst     0x08
        ret     c
        xor     a
        ld      (ns_input_open), a
        ret

; Must be called before reading any input in the output-producing pass.
ns_create_output:
        ld      hl, (ns_output_path)
        ld      de, (ns_cwd)
        ld      a, SYS_FS_CREATE_WRITE
        rst     0x08
        ret     c
        ld      a, 1
        ld      (ns_output_open), a
        ld      hl, 0
        ld      (ns_output_count), hl
        xor     a
        ret

ns_write_byte:
        push    bc
        push    de
        push    hl
        ld      hl, (ns_output_count)
        ld      de, ns_output_buffer
        add     hl, de
        ld      (hl), a
        ld      hl, (ns_output_count)
        inc     hl
        ld      (ns_output_count), hl
        ; Flush once the buffer holds a full 512 bytes. The count is compared
        ; against 512 as a 16-bit value: h>2 is impossible (512-byte buffer),
        ; h==2 flushes when l>=0 (i.e. count>=512). This catches the exact-512
        ; boundary and any overflow, so the buffer never wraps.
        ld      a, h
        cp      2
        jr      c, ns_write_return
        ld      a, h
        cp      3
        jp      nc, ns_write_overflow
        call    ns_write_block
        jr      ns_write_return
ns_write_overflow:
        ld      a, NS_ERR_SHORT_WRITE
        scf
ns_write_return:
        pop     hl
        pop     de
        pop     bc
        ret

; Private: count=1..512. A short successful write is a fatal error, since
; retrying a partial kernel write would violate the shared-buffer rule.
ns_write_block:
        ld      hl, ns_output_buffer
        ld      bc, (ns_output_count)
        ld      a, SYS_FS_WRITE
        rst     0x08
        ret     c
        ld      de, (ns_output_count)
        or      a
        sbc     hl, de
        jr      nz, ns_write_short
        ld      (ns_output_count), hl    ; zero after exact count returned
        xor     a
        ret
ns_write_short:
        ld      a, NS_ERR_SHORT_WRITE
        scf
        ret

; Caller has finished reading and closed input. Tail write and close are
; adjacent filesystem operations: no read/open/directory call in between.
ns_finish_output:
        ld      hl, (ns_output_count)
        ld      a, h
        or      l
        call    nz, ns_write_block
        ret     c
        ld      a, SYS_FS_CLOSE_WRITE
        rst     0x08
        ret     c
        xor     a
        ld      (ns_output_open), a
        ret

; ns_error retains the original error across cleanup syscalls.
ns_abort:
        ld      a, (ns_output_open)
        or      a
        jr      z, ns_abort_input
        ld      a, SYS_FS_ABORT_WRITE
        rst     0x08
        xor     a
        ld      (ns_output_open), a
ns_abort_input:
        jp      ns_close_input

; CRC-16/CCITT-FALSE: A=byte; preserves BC/DE/HL. Initial value FFFFh.
ns_crc_byte:
        push    bc
        push    hl
        ld      hl, (ns_crc)
        xor     h
        ld      h, a
        ld      b, 8
ns_crc_bit:
        add     hl, hl
        jr      nc, ns_crc_next
        ld      a, h
        xor     0x10
        ld      h, a
        ld      a, l
        xor     0x21
        ld      l, a
ns_crc_next:
        djnz    ns_crc_bit
        ld      (ns_crc), hl
        xor     a
        pop     hl
        pop     bc
        ret
