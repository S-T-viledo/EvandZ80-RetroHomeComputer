; Stage 1 of the assembly-native ASM/LINK toolchain: bounded stream I/O
; and two-pass ZE packaging. This is not yet an assembler or a linker.
; RUN STREAM.ZE input output       : byte-for-byte stream copy
; RUN STREAM.ZE input output -z    : raw payload -> Z8AP (BSS=entry=0)
; Destination must not already exist; use a separate .NEW scratch file.

        include "/SRC/COMMON/ABI.INC"
        include "/SRC/COMMON/ERRORS.INC"
        org     APP_LOAD_BASE

NS_ERR_ARGS             equ 0x70
NS_ERR_SIZE             equ 0x71
NS_ERR_CHANGED          equ 0x72
NS_ERR_SHORT_WRITE      equ 0x73

ns_entry:
        ; Explicitly initialize state, also making raw tests independent of
        ; emulator zero-filled memory. Buffer contents need no initialization.
        xor     a
        ld      hl, ns_state
        ld      b, NS_STATE_BYTES
ns_init_loop:
        ld      (hl), a
        inc     hl
        djnz    ns_init_loop
        ld      a, SYS_FS_GET_CWD
        rst     0x08
        jp      c, ns_failed
        ld      (ns_cwd), hl
        ld      hl, ns_args
        ld      bc, 64
        ld      a, SYS_APP_GET_ARGS
        rst     0x08
        jp      c, ns_failed
        call    ns_parse_args
        jp      c, ns_failed
        ld      a, (ns_pack_mode)
        or      a
        jr      z, ns_produce

        ; Dry read: know size/CRC before emitting the unseekable file header.
        call    ns_reset_scan
        call    ns_open_input
        jp      c, ns_failed
ns_measure_loop:
        call    ns_read_byte
        jr      c, ns_measure_end
        call    ns_track_byte
        jp      c, ns_failed
        jr      ns_measure_loop
ns_measure_end:
        or      a
        jp      nz, ns_failed
        call    ns_close_input
        jp      c, ns_failed
        ld      hl, (ns_count)
        ld      a, h
        or      l
        jp      z, ns_bad_size
        ld      (ns_saved_count), hl
        ld      hl, (ns_crc)
        ld      (ns_saved_crc), hl

ns_produce:
        call    ns_create_output
        jp      c, ns_failed
        ld      a, (ns_pack_mode)
        or      a
        jr      z, ns_produce_open
        ld      hl, ns_header
        ld      de, ns_output_buffer
        ld      bc, BIN_HEADER_SIZE
        ldir
        ld      hl, (ns_saved_count)
        ld      (ns_output_buffer + 8), hl
        ld      hl, (ns_saved_crc)
        ld      (ns_output_buffer + 14), hl
        ld      hl, BIN_HEADER_SIZE
        ld      (ns_output_count), hl
        call    ns_reset_scan
ns_produce_open:
        call    ns_open_input
        jp      c, ns_failed
ns_produce_loop:
        call    ns_read_byte
        jr      c, ns_produce_end
        ld      c, a
        ld      a, (ns_pack_mode)
        or      a
        jr      z, ns_produce_byte
        ld      a, c
        call    ns_track_byte
        jp      c, ns_failed
ns_produce_byte:
        ld      a, c
        call    ns_write_byte
        jp      c, ns_failed
        jr      ns_produce_loop
ns_produce_end:
        or      a
        jp      nz, ns_failed
        call    ns_close_input
        jp      c, ns_failed
        ld      a, (ns_pack_mode)
        or      a
        jr      z, ns_commit
        ld      hl, (ns_count)
        ld      de, (ns_saved_count)
        or      a
        sbc     hl, de
        jr      nz, ns_changed
        ld      hl, (ns_crc)
        ld      de, (ns_saved_crc)
        or      a
        sbc     hl, de
        jr      nz, ns_changed
ns_commit:
        call    ns_finish_output
        jr      c, ns_failed
        ld      hl, ns_ok_text
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      e, 0
        jr      ns_exit
ns_changed:
        ld      a, NS_ERR_CHANGED
        jr      ns_failed
ns_bad_size:
        ld      a, NS_ERR_SIZE
ns_failed:
        ld      (ns_error), a
        call    ns_abort
        ld      hl, ns_error_text
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (ns_error)
        push    af
        rrca
        rrca
        rrca
        rrca
        and     15
        call    ns_hex_digit
        pop     af
        and     15
        call    ns_hex_digit
        ld      hl, ns_crlf
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (ns_error)
        ld      e, a
ns_exit:
        ld      a, SYS_APP_EXIT_STATUS
        rst     0x08
        jp      ns_exit                 ; exit cannot return in a valid app

ns_hex_digit:
        add     a, '0'
        cp      '9' + 1
        jr      c, ns_hex_emit
        add     a, 7
ns_hex_emit:
        ld      e, a
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ret

ns_reset_scan:
        ld      hl, 0
        ld      (ns_count), hl
        ld      hl, 0xFFFF
        ld      (ns_crc), hl
        ret

; A=byte; BC preserved. Reject 0xB400 and larger, exactly as the loader.
ns_track_byte:
        push    af
        ld      hl, (ns_count)
        inc     hl
        ld      (ns_count), hl
        ld      a, h
        cp      0xB4
        jr      nc, ns_track_overflow
        pop     af
        jp      ns_crc_byte
ns_track_overflow:
        pop     af
        ld      a, NS_ERR_SIZE
        scf
        ret

ns_parse_args:
        ld      hl, ns_args
        call    ns_token
        jr      c, ns_args_bad
        ld      (ns_input_path), de
        call    ns_token
        jr      c, ns_args_bad
        ld      (ns_output_path), de
        call    ns_token
        jr      c, ns_args_done
        ld      a, (de)
        cp      '-'
        jr      nz, ns_args_bad
        inc     de
        ld      a, (de)
        and     0xDF
        cp      'Z'
        jr      nz, ns_args_bad
        inc     de
        ld      a, (de)
        or      a
        jr      nz, ns_args_bad
        call    ns_token
        jr      nc, ns_args_bad
        ld      a, 1
        ld      (ns_pack_mode), a
ns_args_done:
        xor     a
        ret
ns_args_bad:
        ld      a, NS_ERR_ARGS
        scf
        ret

; Mutable, NUL-terminated argument buffer. HL=cursor; NC/DE=token and
; HL=next cursor, or C at end. Spaces and tabs are separators, no quotes.
ns_token:
        ld      a, (hl)
        or      a
        jr      z, ns_token_end
        cp      ' '
        jr      z, ns_token_skip
        cp      9
        jr      nz, ns_token_start
ns_token_skip:
        inc     hl
        jr      ns_token
ns_token_start:
        ld      d, h
        ld      e, l
ns_token_scan:
        ld      a, (hl)
        or      a
        ret     z
        cp      ' '
        jr      z, ns_token_split
        cp      9
        jr      z, ns_token_split
        inc     hl
        jr      ns_token_scan
ns_token_split:
        xor     a
        ld      (hl), a
        inc     hl
        ret
ns_token_end:
        scf
        ret

        include "/SRC/APP/COMPILER/IO.INC"

ns_header:
        defb    'Z', '8', 'A', 'P', 1, 16
        defw    0, 0, 0, 0, 0
ns_ok_text:
        defm    "STREAM OK"
        defb    13, 10, 0
ns_error_text:
        defm    "STREAM error $"
        defb    0
ns_crlf:
        defb    13, 10, 0

; BSS is described by the ZE header, never emitted as 1 KiB of file zeros.
; Keep the syntax within the planned native assembler's initial subset.
ns_code_end:
ns_state                equ ns_code_end
ns_cwd                  equ ns_state + 0
ns_input_open           equ ns_state + 2
ns_output_open          equ ns_state + 3
ns_input_ptr            equ ns_state + 4
ns_input_left           equ ns_state + 6
ns_output_count         equ ns_state + 8
ns_input_path           equ ns_state + 10
ns_output_path          equ ns_state + 12
ns_pack_mode            equ ns_state + 14
ns_error                equ ns_state + 15
ns_count                equ ns_state + 16
ns_crc                  equ ns_state + 18
ns_saved_count          equ ns_state + 20
ns_saved_crc            equ ns_state + 22
NS_STATE_BYTES          equ 24
ns_args                 equ ns_state + NS_STATE_BYTES
ns_input_buffer         equ ns_args + 64
ns_output_buffer        equ ns_input_buffer + 512
ns_bss_end              equ ns_output_buffer + 512
