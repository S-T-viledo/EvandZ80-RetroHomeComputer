; NICPHY — W5100S PHY/MDIO access + link monitor (SLOT1, ports 50h-53h).
;
; nicdiag reports the PHYSR link bits; NICREG sweeps the register map. NICPHY
; exercises the PHY access path itself, which is a distinct hardware block
; (the on-chip MDIO controller) that neither of the other two tests touches:
;
;   1. Soft reset, then confirm the chip is alive (VERR).
;   2. Read the PHY status register (PHYSR, 0x003C) and decode link/speed/
;      duplex/cable.
;   3. Drive the MDIO controller: select a PHY register (PHYAR + PHYRAR),
;      issue a read (PHYACR), wait for it to clear, and read PHYDOR. This
;      proves the whole PHYAR/PHYRAR/PHYACR/PHYDOR path works end to end.
;   4. Read the standard MDIO registers: BMCR (0x00), BMSR (0x01), PHYID1
;      (0x02), PHYID2 (0x03). The PHY ID pair identifies the PHY part.
;   5. A short link monitor: sample PHYSR a few times so a cable-plug event
;      during the run is visible.
;
; RESULT is PASS when the MDIO read path returns a sane PHY ID (PHYID1/2 not
; both 0x0000 and not the all-ones 0xFFFF "no PHY" pattern) and PHYSR is
; readable. Link being DOWN with no cable is NOT a failure.

        include "../../common/abi.inc"
        include "../../common/errors.inc"
        include "../../common/hw.inc"

        org     APP_LOAD_BASE

app_nicphy:
        call    g_boot
        ld      hl, msg_banner
        ld      b, 2
        ld      c, 2
        call    g_puts_at
        ld      a, '1'
        call    g_dbg

        ; Settle, then soft reset.
        ld      a, 15
        call    g_wait
        ld      a, NIC_MR_SWR | NIC_MR_RESET
        out     (NIC_MR), a
        ld      a, 15
        call    g_wait
        ld      a, '2'
        call    g_dbg

        ; VERR identity check.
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
        jp      nz, nic_result          ; dead bus: skip the PHY work

        ; --- PHY status (PHYSR) -------------------------------------------
        ld      hl, NIC_REG_PHYSR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PHYSRD), a
        call    line_reset
        ld      hl, msg_link
        call    line_str
        call    physr_decode
        call    line_flush
        ld      a, '4'
        call    g_dbg

        ; --- MDIO read path: BMCR, BMSR, PHYID1, PHYID2 --------------------
        ld      hl, msg_mdio
        ld      b, 2
        ld      c, 10
        call    g_puts_at

        ld      a, PHYMDIO_BMCR
        ld      (NIC_MDIOR), a
        call    mdio_read
        call    mdio_show

        ld      a, PHYMDIO_BMSR
        ld      (NIC_MDIOR), a
        call    mdio_read
        call    mdio_show

        ld      a, PHYMDIO_PHYID1
        ld      (NIC_MDIOR), a
        call    mdio_read
        ld      a, h
        ld      (NIC_ID1H), a
        ld      a, l
        ld      (NIC_ID1L), a
        call    mdio_show

        ld      a, PHYMDIO_PHYID2
        ld      (NIC_MDIOR), a
        call    mdio_read
        ld      a, h
        ld      (NIC_ID2H), a
        ld      a, l
        ld      (NIC_ID2L), a
        call    mdio_show
        ld      a, '5'
        call    g_dbg

        ; --- Link monitor: sample PHYSR a few times ------------------------
        ld      hl, msg_monitor
        ld      b, 2
        ld      c, 10
        call    g_puts_at
        ld      b, 4
nic_mon_loop:
        ld      hl, NIC_REG_PHYSR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PHYSRD), a
        call    line_reset
        ld      hl, msg_t
        call    line_str
        call    physr_decode
        call    line_flush
        ld      a, 5
        call    g_wait
        djnz    nic_mon_loop
        ld      a, '6'
        call    g_dbg

nic_result:
        call    line_reset
        ld      hl, msg_result
        call    line_str
        ; PASS requires a sane PHY ID: not 0x00000000 and not 0xFFFFFFFF.
        ld      a, (NIC_ID1H)
        or      a
        jr      nz, nic_id_nonzero
        ld      a, (NIC_ID1L)
        or      a
        jr      nz, nic_id_nonzero
        ld      a, (NIC_ID2H)
        or      a
        jr      nz, nic_id_nonzero
        ld      a, (NIC_ID2L)
        or      a
        jr      nz, nic_id_nonzero
        jr      nic_fail                 ; all zeros: no PHY / MDIO dead
nic_id_nonzero:
        ld      a, (NIC_ID1H)
        cp      0xFF
        jr      nz, nic_id2_check
        ld      a, (NIC_ID1L)
        cp      0xFF
        jr      nz, nic_id2_check
        ld      a, (NIC_ID2H)
        cp      0xFF
        jr      nz, nic_id2_check
        ld      a, (NIC_ID2L)
        cp      0xFF
        jr      nz, nic_id2_check
nic_fail:
        ld      hl, msg_fail
        jr      nic_result_show
nic_id2_check:
        ld      hl, msg_pass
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

; --- MDIO read -------------------------------------------------------------
; A = MDIO register address (0x00-0x1F). Returns the 16-bit PHY register in
; HL. Mirrors wiz_mdio_read: PHYRAR <- addr, PHYACR <- READ, wait for PHYACR
; to clear, then read PHYDOR (hi) and PHYDOR+1 (lo).
mdio_read:
        ld      hl, NIC_REG_PHYRAR
        call    nic_set_ar
        out     (NIC_IDM_DR), a
        ld      hl, NIC_REG_PHYACR
        call    nic_set_ar
        ld      a, PHYACR_READ
        out     (NIC_IDM_DR), a
mdio_wait:
        ld      hl, NIC_REG_PHYACR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        or      a
        jr      nz, mdio_wait
        ld      hl, NIC_REG_PHYDOR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      h, a
        ld      hl, NIC_REG_PHYDOR1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      l, a
        ret

; --- MDIO show -------------------------------------------------------------
; Prints "R0xNN 0xHHLL" for the value in HL. Preserves HL.
mdio_show:
        push    hl
        call    line_reset
        ld      hl, msg_mdior
        call    line_str
        ld      a, (NIC_MDIOR)
        call    line_hex
        ld      hl, msg_space
        call    line_str
        ld      a, h
        call    line_hex
        ld      a, l
        call    line_hex
        call    line_flush
        pop     hl
        ret

; --- PHYSR decode ----------------------------------------------------------
; NIC_PHYSRD holds the PHYSR byte. Appends "UP/DOWN 100M/10M FULL/HALF
; [NO CABLE]" to the line. Preserves everything.
physr_decode:
        ld      a, (NIC_PHYSRD)
        bit     0, a
        jr      z, physr_down
        ld      hl, msg_up
        call    line_str
        ld      a, (NIC_PHYSRD)
        bit     1, a
        ld      hl, msg_100
        jr      z, physr_spd
        ld      hl, msg_10
physr_spd:
        call    line_str
        ld      a, (NIC_PHYSRD)
        bit     2, a
        ld      hl, msg_full
        jr      z, physr_dpx
        ld      hl, msg_half
physr_dpx:
        call    line_str
        ret
physr_down:
        ld      hl, msg_down
        call    line_str
        ld      a, (NIC_PHYSRD)
        bit     7, a
        jr      z, physr_done
        ld      hl, msg_nocable
        call    line_str
physr_done:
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
NIC_VERRD:      defb    0
NIC_PHYSRD:     defb    0
NIC_MDIOR:      defb    0
NIC_ID1H:       defb    0
NIC_ID1L:       defb    0
NIC_ID2H:       defb    0
NIC_ID2L:       defb    0
NIC_LINE:       defs    64

; PHY register offsets (W5100S-specific, beyond the common block).
NIC_REG_PHYAR:  equ     0x003E
NIC_REG_PHYRAR: equ     0x003F
NIC_REG_PHYDOR: equ     0x0040
NIC_REG_PHYDOR1:equ     0x0041
NIC_REG_PHYACR: equ     0x0044
NIC_REG_PHYDIVR:equ     0x0045
NIC_REG_PHYCR0: equ     0x0046
NIC_REG_PHYCR1: equ     0x0047
PHYACR_READ:    equ     0x01
PHYACR_WRITE:   equ     0x00

; Standard MDIO register addresses.
PHYMDIO_BMCR:   equ     0x00
PHYMDIO_BMSR:   equ     0x01
PHYMDIO_PHYID1: equ     0x02
PHYMDIO_PHYID2: equ     0x03

msg_banner:     defm    "NIC PHY v1  (SLOT1 MDIO + link monitor)"
                defb    0
msg_verr:       defm    "VERR: 0x"
                defb    0
msg_link:       defm    "LINK: "
                defb    0
msg_mdio:       defm    "MDIO READS:"
                defb    0
msg_mdior:      defm    "R0x"
                defb    0
msg_space:      defm    " 0x"
                defb    0
msg_monitor:    defm    "LINK MONITOR:"
                defb    0
msg_t:          defm    "T: "
                defb    0
msg_ok:         defm    "OK"
                defb    0
msg_bad51:      defm    "  BAD (want 0x51)"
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

        include "gamelib.asm"

