; NICDIAG ? W5100S NIC card bring-up diagnostic (SLOT1, ports 50h-53h).
;
; Runs the power-on checks from the hardware plan (?8 checklist):
;   1. Soft reset via MR.RST (self-clearing), then MR readback: reset 0x03.
;   2. VERR chip-version readback (0x0080, must read 0x51).
;   3. SHAR write/readback (0x0009-0x000E) via OTIR/INIR ? proves the data
;      bus in both directions plus the IDM auto-increment.
;   4. TCNTR free-run check (0x0082) ? the 100us ticker must advance,
;      proving the chip clock is alive.
;   5. PHYSR link report (0x003C): link/cable/speed/duplex. Informational
;      only ? no cable is not a hardware fault and never fails RESULT.
;
; RESULT is PASS only when checks 1-4 all pass. When VERR fails the bus is
; presumed dead and the remaining reads are skipped (they would only sample
; a floating bus). The soft reset leaves SHAR = 5A A5 C3 3C 0F F0; the real
; driver rewrites it during init anyway.

        include "/COMMON/ABI.INC"
        include "/COMMON/ERRORS.INC"
        include "/COMMON/HW.INC"

        org     APP_LOAD_BASE

app_nicdiag:
        call    g_boot
        ld      hl, msg_banner
        ld      b, 2
        ld      c, 2
        call    g_puts_at
        ld      a, '1'
        call    g_dbg

        ; Settle ~150ms, then soft-reset the chip. MR.RST self-clears and
        ; internal init needs >=60.3ms, so wait another 15 ticks after it.
        ld      a, 15
        call    g_wait
        ld      a, NIC_MR_SWR | NIC_MR_RESET
        out     (NIC_MR), a
        ld      a, 15
        call    g_wait
        ld      a, '2'
        call    g_dbg

        ; MR readback: reset value 0x03.
        ld      hl, NIC_REG_MR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_MRRD), a
        call    line_reset
        ld      hl, msg_mr
        call    line_str
        ld      a, (NIC_MRRD)
        call    line_hex
        ld      a, (NIC_MRRD)
        cp      NIC_MR_RESET
        ld      hl, msg_ok
        jr      z, nic_mr_show
        ld      hl, msg_bad3
nic_mr_show:
        call    line_str
        call    line_flush

        ; VERR: the chip identity probe.
        ld      hl, NIC_REG_VERR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_VERRD), a
        call    line_reset
        ld      hl, msg_verr
        call    line_str
        ld      a, (NIC_VERRD)
        call    line_hex
        ld      a, (NIC_VERRD)
        cp      NIC_VERR_VALUE
        ld      hl, msg_ok
        jr      z, nic_verr_show
        ld      hl, msg_bad51
nic_verr_show:
        call    line_str
        call    line_flush
        ld      a, '3'
        call    g_dbg
        ld      a, (NIC_VERRD)
        cp      NIC_VERR_VALUE
        jp      nz, nic_result          ; dead bus: skip the remaining reads

        ; SHAR write/readback, 6 bytes through the auto-increment window.
        ld      hl, NIC_REG_SHAR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0600 ; B=6 bytes, C=data port
        ld      hl, NIC_PATTERN
        otir
        ld      hl, NIC_REG_SHAR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0600
        ld      hl, NIC_RDBUF
        inir
        ld      hl, NIC_PATTERN
        ld      de, NIC_RDBUF
        ld      b, 6
nic_shar_cmp:
        ld      a, (de)
        cp      (hl)
        jr      nz, nic_shar_miss
        inc     hl
        inc     de
        djnz    nic_shar_cmp
        ld      a, 0xFF
        ld      (NIC_SHIDX), a
        jr      nic_shar_show
nic_shar_miss:
        ld      a, 6
        sub     b                       ; 0-based index of the bad byte
        ld      (NIC_SHIDX), a
        ld      a, (hl)
        ld      (NIC_SHW), a
        ld      a, (de)
        ld      (NIC_SHR), a
nic_shar_show:
        call    line_reset
        ld      hl, msg_shar
        call    line_str
        ld      a, (NIC_SHIDX)
        inc     a
        jr      nz, nic_shar_bad
        ld      hl, msg_ok
        call    line_str
        jr      nic_shar_done
nic_shar_bad:
        ld      hl, msg_sharfail
        call    line_str
        ld      a, (NIC_SHIDX)
        add     a, '0'
        call    line_ch
        ld      hl, msg_wr
        call    line_str
        ld      a, (NIC_SHW)
        call    line_hex
        ld      hl, msg_rd
        call    line_str
        ld      a, (NIC_SHR)
        call    line_hex
nic_shar_done:
        call    line_flush
        ld      a, '4'
        call    g_dbg

        ; TCNTR: the 100us ticker must advance. 100ms is ~1000 counts, so
        ; an unchanged low byte means the chip clock is not running.
        ld      hl, NIC_REG_TCNTR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_TC0), a
        ld      a, 10
        call    g_wait
        ld      hl, NIC_REG_TCNTR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_TC1), a
        call    line_reset
        ld      hl, msg_tcntr
        call    line_str
        ld      a, (NIC_TC0)
        ld      b, a
        ld      a, (NIC_TC1)
        cp      b
        ld      hl, msg_run
        jr      nz, nic_tc_show
        ld      hl, msg_frozen
nic_tc_show:
        call    line_str
        call    line_flush

        ; PHYSR: informational link report, not part of PASS.
        ld      hl, NIC_REG_PHYSR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PHYSRD), a
        call    line_reset
        ld      hl, msg_link
        call    line_str
        ld      a, (NIC_PHYSRD)
        bit     0, a
        jr      z, nic_link_down
        ld      hl, msg_up
        call    line_str
        ld      a, (NIC_PHYSRD)
        bit     1, a
        ld      hl, msg_100
        jr      z, nic_spd_show
        ld      hl, msg_10
nic_spd_show:
        call    line_str
        ld      a, (NIC_PHYSRD)
        bit     2, a
        ld      hl, msg_full
        jr      z, nic_dpx_show
        ld      hl, msg_half
nic_dpx_show:
        call    line_str
        jr      nic_link_done
nic_link_down:
        ld      hl, msg_down
        call    line_str
        ld      a, (NIC_PHYSRD)
        bit     7, a
        jr      z, nic_link_done
        ld      hl, msg_nocable
        call    line_str
nic_link_done:
        call    line_flush
        ld      a, '5'
        call    g_dbg

nic_result:
        call    line_reset
        ld      hl, msg_result
        call    line_str
        ld      a, (NIC_MRRD)
        cp      NIC_MR_RESET
        jr      nz, nic_fail
        ld      a, (NIC_VERRD)
        cp      NIC_VERR_VALUE
        jr      nz, nic_fail
        ld      a, (NIC_SHIDX)
        inc     a
        jr      nz, nic_fail
        ld      a, (NIC_TC0)
        ld      b, a
        ld      a, (NIC_TC1)
        cp      b
        jr      z, nic_fail
        ld      hl, msg_pass
        jr      nic_result_show
nic_fail:
        ld      hl, msg_fail
nic_result_show:
        call    line_str
        call    line_flush

        ld      hl, msg_press
        ld      b, 2
        ld      c, 10
        call    g_puts_at
nic_wait_key:
        ld      a, SYS_CONSOLE_POLL
        rst     0x08
        or      a
        jr      z, nic_wait_key
        jp      g_exit

; --- indirect-window helpers -----------------------------------------------

; HL = W5100S register offset. Clobbers A only.
nic_set_ar:
        ld      a, h
        out     (NIC_IDM_ARH), a
        ld      a, l
        out     (NIC_IDM_ARL), a
        ret

; --- one-line report helpers ------------------------------------------------
; Compose a line in NIC_LINE through line_reset/line_str/line_hex/line_ch,
; then line_flush prints it at column 2 on the next row. Rows stay within
; the 30-row GPU and 24-row serial console.

line_reset:
        ld      hl, NIC_LINE
        ld      (NIC_LPOS), hl
        ret

; A = one byte appended to the line. Preserves HL.
line_ch:
        push    hl
        ld      hl, (NIC_LPOS)
        ld      (hl), a
        inc     hl
        ld      (hl), 0
        ld      (NIC_LPOS), hl
        pop     hl
        ret

; HL = zero-terminated string appended to the line. Preserves HL.
line_str:
        ld      a, (hl)
        or      a
        ret     z
        call    line_ch
        inc     hl
        jr      line_str

; A appended as two hex digits. Preserves everything.
line_hex:
        push    af
        push    bc
        ld      b, a
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        call    line_nib
        ld      a, b
        and     0x0F
        call    line_nib
        pop     bc
        pop     af
        ret

line_nib:
        cp      0x0A
        jr      c, line_nib_digit
        add     a, 'A' - 0x0A
        jr      line_nib_put
line_nib_digit:
        add     a, '0'
line_nib_put:
        jp      line_ch

; Print the line at column 2 on the next row. Clobbers AF/BC/DE (via g_puts_at).
line_flush:
        push    af
        push    bc
        push    hl
        ld      a, (NIC_ROW)
        ld      c, a
        inc     a
        ld      (NIC_ROW), a
        ld      b, 2
        ld      hl, NIC_LINE
        call    g_puts_at
        pop     hl
        pop     bc
        pop     af
        ret

; --- data (payload lives in RAM, so this is writable) -----------------------

NIC_ROW:        defb    3               ; next line_flush row
NIC_LPOS:       defw    NIC_LINE
NIC_MRRD:       defb    0
NIC_VERRD:      defb    0
NIC_PHYSRD:     defb    0
NIC_TC0:        defb    0
NIC_TC1:        defb    0
NIC_SHIDX:      defb    0               ; mismatch index; 0xFF = all match
NIC_SHW:        defb    0
NIC_SHR:        defb    0
NIC_LINE:       defs    64
NIC_PATTERN:    defb    0x5A, 0xA5, 0xC3, 0x3C, 0x0F, 0xF0
NIC_RDBUF:      defs    6

msg_banner:     defm    "NIC DIAG v1  (SLOT1 50h-53h indirect)"
                defb    0
msg_mr:         defm    "MR: 0x"
                defb    0
msg_verr:       defm    "VERR: 0x"
                defb    0
msg_shar:       defm    "SHAR R/W: "
                defb    0
msg_sharfail:   defm    "FAIL @"
                defb    0
msg_wr:         defm    " wr 0x"
                defb    0
msg_rd:         defm    " rd 0x"
                defb    0
msg_tcntr:      defm    "TCNTR: "
                defb    0
msg_link:       defm    "LINK: "
                defb    0
msg_ok:         defm    "OK"
                defb    0
msg_bad3:       defm    "  BAD (want 0x03)"
                defb    0
msg_bad51:      defm    "  BAD (want 0x51)"
                defb    0
msg_run:        defm    "RUN"
                defb    0
msg_frozen:     defm    "FROZEN"
                defb    0
msg_up:         defm    "UP "
                defb    0
msg_down:       defm    "DOWN"
                defb    0
msg_100:        defm    "100M "
                defb    0
msg_10:         defm    "10M "
                defb    0
msg_full:       defm    "FULL"
                defb    0
msg_half:       defm    "HALF"
                defb    0
msg_nocable:    defm    " (no cable)"
                defb    0
msg_result:     defm    "RESULT: "
                defb    0
msg_pass:       defm    "PASS"
                defb    0
msg_fail:       defm    "FAIL"
                defb    0
msg_press:      defm    "Press any key to return to the Shell."
                defb    0

        ; The library follows the application inside the same payload so the
        ; Z8AP entry (offset 0) is the app's own first instruction. z80asm
        ; ignores an org that comes after emitted code, which is why the
        ; library must not be included above the org either.
        include "/SRC/APPS/GAMELIB.ASM"
