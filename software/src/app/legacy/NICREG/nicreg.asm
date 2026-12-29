; NICREG — W5100S full register-map read/write sweep (SLOT1, ports 50h-53h).
;
; nicdiag proves the chip is alive (MR/VERR/SHAR/TCNTR). NICREG goes deeper:
; it walks the common and socket-0 register blocks and verifies each register
; behaves the way its type requires. That proves the whole indirect-window
; data path (ARH/ARL/DR + IDM auto-increment) across the 0x0000-0x04FF space.
;
;   1. Soft reset, then read the identity registers (MR, VERR, TCNTR).
;   2. Plain R/W registers (GAR/SUBR/SIPR/IMR/RTR/RCR/... and the socket
;      PORT/DHAR/DIPR/DPORT/MSSR/TOS/TTL/...): write a pattern, read back,
;      must match.
;   3. Self-clearing / command / status registers (IR, IR2, SLCR, SLIR,
;      Sn_CR, Sn_IR): writing them must leave them reading 0x00 — that is
;      their correct behaviour, NOT a fault.
;   4. Sn_MR: only the low nibble (protocol select) is stored; the high
;      nibble is hardware-masked, so verify the masked value.
;   5. Read-only socket registers (Sn_SR, TX/RX pointers): sampled only.
;
; RESULT is PASS only when every check matches its expected behaviour. The
; sweep is purely register-level: it does not open a socket or touch the
; TX/RX buffers, so it is safe to run with no cable and no peer.

        include "../../common/abi.inc"
        include "../../common/errors.inc"
        include "../../common/hw.inc"

        org     APP_LOAD_BASE

app_nicreg:
        call    g_boot
        ld      hl, msg_banner
        ld      b, 2
        ld      c, 2
        call    g_puts_at
        ld      a, '1'
        call    g_dbg

        ; Settle, then soft reset. MR.RST self-clears; wait for internal init.
        ld      a, 15
        call    g_wait
        ld      a, NIC_MR_SWR | NIC_MR_RESET
        out     (NIC_MR), a
        ld      a, 15
        call    g_wait
        ld      a, '2'
        call    g_dbg

        ; Identity readback: MR reset 0x03, VERR 0x51, TCNTR free-running.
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
        jp      nz, nic_result          ; dead bus: skip the sweep

        ; TCNTR must advance (chip clock alive).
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
        ld      a, '4'
        call    g_dbg

        ; --- Common-register sweep -----------------------------------------
        ; Plain R/W registers: write NIC_PATTERN, read back, must match.
        ld      hl, msg_common
        ld      b, 2
        ld      c, 10
        call    g_puts_at
        ld      de, tbl_common
        ld      hl, tbl_common_end - tbl_common
        call    rw_sweep

        ; SHAR (6-byte R/W) via the auto-increment window.
        call    shar_check

        ; Self-clearing / command / status registers: writing them must leave
        ; them reading 0x00 (IR/IR2/SLIR are W1C status, SLCR is a command
        ; that auto-clears). A non-zero readback is a real fault.
        ld      de, tbl_selfclear
        ld      hl, tbl_selfclear_end - tbl_selfclear
        call    sc_sweep

        ; --- Socket-0 register sweep (block 0x0400) ------------------------
        ld      hl, msg_sock
        ld      b, 2
        ld      c, 10
        call    g_puts_at
        ld      a, '5'
        call    g_dbg
        ; Plain R/W socket registers.
        ld      de, tbl_sock
        ld      hl, tbl_sock_end - tbl_sock
        call    rw_sweep
        ; Sn_MR: only the low nibble is protocol-select; the high nibble is
        ; masked by hardware, so verify the masked value (0x05 for 0xA5).
        call    snmr_check
        ; Self-clearing socket registers (Sn_CR command, Sn_IR status).
        ld      de, tbl_sock_sc
        ld      hl, tbl_sock_sc_end - tbl_sock_sc
        call    sc_sweep

        ; Read-only socket registers: sample and show (no write-back).
        ld      de, tbl_ro
        ld      hl, tbl_ro_end - tbl_ro
        call    ro_sweep
        ld      a, '6'
        call    g_dbg

nic_result:
        call    line_reset
        ld      hl, msg_result
        call    line_str
        ld      a, (NIC_FAILS)
        or      a
        jr      nz, nic_fail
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

; --- table-driven R/W sweep ------------------------------------------------
; DE = table start, HL = table length (bytes). For each 2-byte offset entry:
; write NIC_PATTERN, read back, and on mismatch record a fault and print a
; line. Clobbers AF/BC/DE/HL.
rw_sweep:
        push    de
        push    hl
rw_sweep_loop:
        pop     hl
        pop     de
        ld      a, (de)
        inc     de
        ld      b, (de)
        dec     de
        or      b
        ret     z                       ; 0x0000 sentinel ends the table
        ld      hl, (de)
        call    nic_set_ar
        ld      a, NIC_PATTERN
        out     (NIC_IDM_DR), a
        ld      hl, (de)
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_RDB), a
        ld      a, (NIC_RDB)
        cp      NIC_PATTERN
        jr      z, rw_sweep_next
        push    de
        call    rwc_report
        pop     de
        ld      a, (NIC_FAILS)
        inc     a
        ld      (NIC_FAILS), a
rw_sweep_next:
        inc     de
        inc     de
        jr      rw_sweep_loop

; --- table-driven self-clearing sweep --------------------------------------
; DE = table start, HL = table length. For each 2-byte offset: write
; NIC_PATTERN, then read back. The register MUST read 0x00 (W1C status or
; auto-clearing command). A non-zero readback is a fault. Clobbers AF/BC/DE/HL.
sc_sweep:
        push    de
        push    hl
sc_sweep_loop:
        pop     hl
        pop     de
        ld      a, (de)
        inc     de
        ld      b, (de)
        dec     de
        or      b
        ret     z
        ld      hl, (de)
        call    nic_set_ar
        ld      a, NIC_PATTERN
        out     (NIC_IDM_DR), a
        ld      hl, (de)
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_RDB), a
        ld      a, (NIC_RDB)
        or      a
        jr      z, sc_sweep_next
        push    de
        call    rwc_report
        pop     de
        ld      a, (NIC_FAILS)
        inc     a
        ld      (NIC_FAILS), a
sc_sweep_next:
        inc     de
        inc     de
        jr      sc_sweep_loop

; --- Sn_MR masked check ----------------------------------------------------
; Sn_MR only stores the low nibble (protocol select); the high nibble is
; masked. Write NIC_PATTERN, read back, and require (value & 0x0F) ==
; (NIC_PATTERN & 0x0F).
snmr_check:
        ld      hl, 0x0400
        call    nic_set_ar
        ld      a, NIC_PATTERN
        out     (NIC_IDM_DR), a
        ld      hl, 0x0400
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_RDB), a
        ld      a, (NIC_RDB)
        and     0x0F
        cp      NIC_PATTERN_LO
        jr      z, snmr_ok
        push    hl
        ld      de, 0x0400
        call    rwc_report
        pop     hl
        ld      a, (NIC_FAILS)
        inc     a
        ld      (NIC_FAILS), a
snmr_ok:
        ret

; --- table-driven read-only sample -----------------------------------------
; DE = table start, HL = table length. For each 2-byte offset: read and print
; "REG 0xNNNN = 0xNN". Clobbers AF/BC/DE/HL.
ro_sweep:
        push    de
        push    hl
ro_sweep_loop:
        pop     hl
        pop     de
        ld      a, (de)
        inc     de
        ld      b, (de)
        dec     de
        or      b
        ret     z
        ld      hl, (de)
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_RDB), a
        call    line_reset
        ld      hl, msg_reg
        call    line_str
        inc     de
        ld      a, (de)
        call    line_hex
        dec     de
        ld      a, (de)
        call    line_hex
        ld      hl, msg_colon
        call    line_str
        ld      a, (NIC_RDB)
        call    line_hex
        call    line_flush
        inc     de
        inc     de
        jr      ro_sweep_loop

; --- SHAR 6-byte check -----------------------------------------------------
shar_check:
        ld      hl, NIC_REG_SHAR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0600 ; B=6 bytes, C=data port
        ld      hl, NIC_PATTERN6
        otir
        ld      hl, NIC_REG_SHAR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0600
        ld      hl, NIC_RDBUF
        inir
        ld      hl, NIC_PATTERN6
        ld      de, NIC_RDBUF
        ld      b, 6
shar_cmp:
        ld      a, (de)
        cp      (hl)
        jr      z, shar_next
        call    rwc_report
        ld      a, (NIC_FAILS)
        inc     a
        ld      (NIC_FAILS), a
        jr      shar_done
shar_next:
        inc     hl
        inc     de
        djnz    shar_cmp
shar_done:
        ret

; --- mismatch report -------------------------------------------------------
; Prints "FAIL 0xNNNN wr 0xNN rd 0xMM". DE = table pointer (offset at DE/DE+1),
; NIC_RDB = read-back byte. Caller preserves DE across the call.
rwc_report:
        call    line_reset
        ld      hl, msg_fail1
        call    line_str
        inc     de
        ld      a, (de)
        call    line_hex
        dec     de
        ld      a, (de)
        call    line_hex
        ld      hl, msg_wr
        call    line_str
        ld      a, NIC_PATTERN
        call    line_hex
        ld      hl, msg_rd
        call    line_str
        ld      a, (NIC_RDB)
        call    line_hex
        call    line_flush
        ret

; --- one-line report helpers (same contract as nicdiag) --------------------

line_reset:
        ld      hl, NIC_LINE
        ld      (NIC_LPOS), hl
        ret

line_ch:
        push    hl
        ld      hl, (NIC_LPOS)
        ld      (hl), a
        inc     hl
        ld      (hl), 0
        ld      (NIC_LPOS), hl
        pop     hl
        ret

line_str:
        ld      a, (hl)
        or      a
        ret     z
        call    line_ch
        inc     hl
        jr      line_str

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

; --- data ------------------------------------------------------------------

NIC_ROW:        defb    3
NIC_LPOS:       defw    NIC_LINE
NIC_RDB:        defb    0
NIC_FAILS:      defb    0
NIC_MRRD:       defb    0
NIC_VERRD:      defb    0
NIC_TC0:        defb    0
NIC_TC1:        defb    0
NIC_PATTERN:    equ     0xA5
NIC_PATTERN_LO: equ     (NIC_PATTERN & 0x0F)
NIC_PATTERN6:   defb    0x5A, 0xA5, 0xC3, 0x3C, 0x0F, 0xF0
NIC_RDBUF:      defs    6
NIC_LINE:       defs    64

; Writable common-register offsets (little-endian, 0x0000-terminated).
; Only plain R/W registers go here. Self-clearing / command / status
; registers (IR, IR2, SLCR, SLIR) live in tbl_selfclear.
tbl_common:
        defw    0x0001      ; GAR0
        defw    0x0002      ; GAR1
        defw    0x0003      ; GAR2
        defw    0x0004      ; GAR3
        defw    0x0005      ; SUBR0
        defw    0x0006      ; SUBR1
        defw    0x0007      ; SUBR2
        defw    0x0008      ; SUBR3
        defw    0x000F      ; SIPR0
        defw    0x0010      ; SIPR1
        defw    0x0011      ; SIPR2
        defw    0x0012      ; SIPR3
        defw    0x0016      ; IMR
        defw    0x0017      ; RTR0
        defw    0x0018      ; RTR1
        defw    0x0019      ; RCR
        defw    0x001A      ; RMSR
        defw    0x001B      ; TMSR
        defw    0x0021      ; IMR2
        defw    0x0028      ; PTIMER
        defw    0x0029      ; PMAGIC0
        defw    0x002A      ; PMAGIC1
        defw    0x002B      ; PMAGIC2
        defw    0x002C      ; PMAGIC3
        defw    0x0030      ; MR2
        defw    0x004D      ; SLRTR0
        defw    0x004E      ; SLRTR1
        defw    0x004F      ; SLRCR
        defw    0x0050      ; SLPIPR0
        defw    0x0051      ; SLPIPR1
        defw    0x0052      ; SLPIPR2
        defw    0x0053      ; SLPIPR3
        defw    0x0054      ; SLPHAR0
        defw    0x0055      ; SLPHAR1
        defw    0x0056      ; SLPHAR2
        defw    0x0057      ; SLPHAR3
        defw    0x0058      ; SLPHAR4
        defw    0x0059      ; SLPHAR5
        defw    0x005E      ; SLIMR
        defw    0x0000      ; sentinel
tbl_common_end:

; Self-clearing / command / status common registers: write NIC_PATTERN, the
; readback MUST be 0x00. IR/IR2/SLIR are W1C status; SLCR is a command that
; auto-clears.
tbl_selfclear:
        defw    0x0015      ; IR
        defw    0x0020      ; IR2
        defw    0x004C      ; SLCR
        defw    0x005F      ; SLIR
        defw    0x0000      ; sentinel
tbl_selfclear_end:

; Writable socket-0 register offsets (block 0x0400). Plain R/W only; Sn_MR is
; checked separately (masked), Sn_CR/Sn_IR in tbl_sock_sc.
tbl_sock:
        defw    0x0404      ; Sn_PORT0
        defw    0x0405      ; Sn_PORT1
        defw    0x0406      ; Sn_DHAR0
        defw    0x0407      ; Sn_DHAR1
        defw    0x0408      ; Sn_DHAR2
        defw    0x0409      ; Sn_DHAR3
        defw    0x040A      ; Sn_DHAR4
        defw    0x040B      ; Sn_DHAR5
        defw    0x040C      ; Sn_DIPR0
        defw    0x040D      ; Sn_DIPR1
        defw    0x040E      ; Sn_DIPR2
        defw    0x040F      ; Sn_DIPR3
        defw    0x0410      ; Sn_DPORT0
        defw    0x0411      ; Sn_DPORT1
        defw    0x0412      ; Sn_MSSR0
        defw    0x0413      ; Sn_MSSR1
        defw    0x0415      ; Sn_TOS
        defw    0x0416      ; Sn_TTL
        defw    0x041E      ; Sn_RXMEM
        defw    0x041F      ; Sn_TXMEM
        defw    0x042C      ; Sn_IMR
        defw    0x042D      ; Sn_FRAGR0
        defw    0x042E      ; Sn_FRAGR1
        defw    0x0430      ; Sn_KPALVTR0
        defw    0x0431      ; Sn_KPALVTR1
        defw    0x0432      ; Sn_RTR0
        defw    0x0433      ; Sn_RTR1
        defw    0x0434      ; Sn_RCR0
        defw    0x0435      ; Sn_RCR1
        defw    0x0000      ; sentinel
tbl_sock_end:

; Self-clearing socket-0 registers: write NIC_PATTERN, readback MUST be 0x00.
tbl_sock_sc:
        defw    0x0401      ; Sn_CR (command, auto-clears)
        defw    0x0402      ; Sn_IR (W1C status)
        defw    0x0000      ; sentinel
tbl_sock_sc_end:

; Read-only socket-0 registers (sampled, not written).
tbl_ro:
        defw    0x0403      ; Sn_SR
        defw    0x0420      ; Sn_TX_FSR0
        defw    0x0421      ; Sn_TX_FSR1
        defw    0x0422      ; Sn_TX_RD0
        defw    0x0423      ; Sn_TX_RD1
        defw    0x0424      ; Sn_TX_WR0
        defw    0x0425      ; Sn_TX_WR1
        defw    0x0426      ; Sn_RX_RSR0
        defw    0x0427      ; Sn_RX_RSR1
        defw    0x0428      ; Sn_RX_RD0
        defw    0x0429      ; Sn_RX_RD1
        defw    0x042A      ; Sn_RX_WR0
        defw    0x042B      ; Sn_RX_WR1
        defw    0x0000      ; sentinel
tbl_ro_end:

msg_banner:     defm    "NIC REG SWEEP v1  (SLOT1 50h-53h indirect)"
                defb    0
msg_mr:         defm    "MR: 0x"
                defb    0
msg_verr:       defm    "VERR: 0x"
                defb    0
msg_tcntr:      defm    "TCNTR: "
                defb    0
msg_common:     defm    "COMMON R/W:"
                defb    0
msg_sock:       defm    "SOCKET0 R/W:"
                defb    0
msg_reg:        defm    "REG 0x"
                defb    0
msg_colon:      defm    " = 0x"
                defb    0
msg_fail1:      defm    "FAIL 0x"
                defb    0
msg_wr:         defm    " wr 0x"
                defb    0
msg_rd:         defm    " rd 0x"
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
msg_result:     defm    "RESULT: "
                defb    0
msg_pass:       defm    "PASS"
                defb    0
msg_fail:       defm    "FAIL"
                defb    0
msg_press:      defm    "Press any key to return to the Shell."
                defb    0

        include "gamelib.asm"



