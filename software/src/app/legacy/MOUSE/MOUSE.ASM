; MOUSE — PS/2 mouse probe application (serial console only, no GPU use).
;
; Mirrors the kernel's PS/2 keyboard architecture on the mouse wiring:
;   CH3/TRG3 counter interrupts (control 0xD7, rising edge) capture the
;   HCT14-inverted mouse CLK; each ISR samples PIO PA4 (MOUSE_DATA) into a
;   raw ring; frame assembly (11-bit, odd parity, stop) runs in main context.
;   The device sends 3-byte packets: [flags/buttons][DX][DY].
;
; Differences from the keyboard ISR that are LOAD-BEARING:
;   - This ISR must NOT use the alternate register set. The keyboard CH2 ISR
;     owns AF'/HL' (H'=F4h) and, being higher priority, can nest inside this
;     one; a second shadow user would corrupt it. Plain push/pop only.
;   - No EI in the body: CH3 is the lowest daisy-chain priority, so nothing
;     may preempt it anyway, and this keeps the ISR self-contained.
;
; Console interaction:
;   R = re-run the reset handshake (FF -> FA AA 00 -> F4 -> FA)
;   Q = quit (teardown CH3, restore keyboard PIO mask, SYS_APP_EXIT)
;
; Emulator coding discipline (pip z80==1.2.0 library bugs): no RLCA/RRCA/
; RLA/RRA (implemented as shifts), no LDIR. Bit extraction and packet sign
; extension use and/bit/add/sub only. Every wait loop has a timeout so a
; missing or dead mouse can never hang the application.
;
; v2 (2026-09-27, after the v1 hardware run): (1) m_line_test now issues a
; full mode-set (0xCF) before the direction mask — a bare mask write with
; D3-D0=0011 is an interrupt command and changed nothing, which is why both
; drive self-tests read BROKEN; (2) CTC CH3 time constant is 1, not 0
; (=256); (3) the ISR and pump ring pointers wrap at the ring end instead
; of walking into BSS; (4) the heartbeat appends "E=xx", an 8-bit count of
; raw TRG3-edge samples the assembler drained — a fast-rising E while the
; mouse sits still means TRG3 noise (floating HCT14 input), a quiet E with
; garbled serial means the console wiring.
;
; v3 (2026-09-27, after the v2 hardware run: drive tests PASS but the mouse
; never answered): (1) m_swap_probe runs at startup — a mirrored-RTS oracle
; that distinguishes a CLK/DATA swap at the PS/2 socket from correct wiring
; with an absent mouse (the drive tests cannot see the socket itself);
; (2) the heartbeat prints the tick twice, decimal and hex ("TICK=1234/04D2
; E=xx") — decimal comes out of m_dec_hl's long division loops, hex does
; not, so whichever segment garbles on hardware points at the emitter.

        include "../../common/abi.inc"
        include "../../common/hw.inc"

; Mouse line roles (IO.pdf, Final_board2_2): PA4=MOUSE_DATA in, PA5=MOUSE_CLK
; in, PA6=DATA drive, PA7=CLK drive (both HCT07 open-collector buffers).
M_MOUSE_PIO_MASK        equ 0x33        ; inputs PA0,PA1,PA4,PA5; outputs PA2,PA3,PA6,PA7
M_KBD_PIO_MASK          equ 0xF3        ; kernel keyboard_init value (restored on exit)
M_CH3_MOUSE_CTRL        equ 0xD7        ; counter mode, rising TRG edge, TC follows, int on
M_IM2_MOUSE_SLOT        equ IM2_TABLE_BASE + CTC_IM2_VECTOR + 6   ; 0xFE46

        org     APP_LOAD_BASE

app_mouse:
        call    m_init_vars
        ld      hl, m_banner
        call    m_puts
        call    m_line_test
        call    m_rts_probe
        call    m_install
        call    m_handshake
m_main_loop:
        call    m_pump
        ld      a, (M_PKT_FLAG)
        or      a
        jr      z, m_main_no_pkt
        xor     a
        ld      (M_PKT_FLAG), a
        call    m_show_packet
m_main_no_pkt:
        ; Refresh the tick snapshot once per loop (frame staleness, heartbeat,
        ; no-signal and handshake deadlines all read the snapshot).
        ld      de, M_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        call    m_heartbeat
        call    m_nosignal
        ld      a, SYS_CONSOLE_POLL
        rst     0x08
        or      a
        jr      z, m_main_loop
        ld      a, l
        cp      'q'
        jp      z, m_exit
        cp      'Q'
        jp      z, m_exit
        cp      'r'
        jr      z, m_main_hs
        cp      'R'
        jr      z, m_main_hs
        cp      'p'
        jr      z, m_main_rts
        cp      'P'
        jr      z, m_main_rts
        jr      m_main_loop
m_main_hs:
        ld      hl, m_hs_key_msg
        call    m_puts
        call    m_handshake
        jp      m_main_loop
m_main_rts:
        ld      hl, m_rts_key_msg
        call    m_puts
        call    m_rts_probe
        jp      m_main_loop

; -------------------------------------------------------------------- BSS --
; Zeroed by m_init_vars in three passes (djnz is 8-bit: no pass may exceed
; 256 bytes). Never rely on RAM power-up state.

M_TICKS:        defs 4
M_RING:         defs 256
M_RING_WR:      defs 2
M_RING_RD:      defs 2
M_STATE:        defs 1
M_SHIFT:        defs 1
M_MASK:         defs 1
M_PARITY:       defs 1
M_LAST_TICK:    defs 1
M_BYTE:         defs 1
M_BYTE_FLAG:    defs 1
M_PKT_STATE:    defs 1
M_PKT:          defs 3
M_POSX:         defs 2
M_POSY:         defs 2
M_BTNS:         defs 1
M_PKT_FLAG:     defs 1
M_ERRS:         defs 2
M_LAST_PKT_TICK: defs 1
M_NOSIG:        defs 1
M_HB_TICK:      defs 2
M_HB_SNAP:      defs 2
M_EDGE_LO:      defs 1
M_REPORTING:    defs 1
M_HS_MODE:      defs 1
M_HS_WANT:      defs 1
M_HS_PTR:       defs 2
M_HS_DL:        defs 1
M_HS_BUF:       defs 3
M_TX_STAGE:     defs 1          ; which m_tx_byte wait failed (see m_tx_fail_print)
M_VARS_END      equ M_TX_STAGE + 1

; Ring wrap bookkeeping (mouse_bit_isr / m_pump): the ring is 256 bytes at
; M_RING, so the first out-of-ring address is M_RING+256 — high byte
; (M_RING>>8)+1, low byte same as M_RING's. No in-ring address satisfies
; both, so the pair is an exact end-of-ring test whatever the code size.
M_WREND_H       equ (M_RING >> 8) + 1
M_WREND_L       equ M_RING & 0xFF

m_init_vars:
        xor     a
        ld      hl, M_TICKS
        ld      b, M_RING - M_TICKS             ; 4 bytes
m_iv1:
        ld      (hl), a
        inc     hl
        djnz    m_iv1
        ld      hl, M_RING
        ld      b, 0                            ; exactly 256 bytes
m_iv2:
        ld      (hl), a
        inc     hl
        djnz    m_iv2
        ld      hl, M_RING_WR
        ld      b, M_VARS_END - M_RING_WR       ; 35 bytes
m_iv3:
        ld      (hl), a
        inc     hl
        djnz    m_iv3
        ld      hl, M_RING
        ld      (M_RING_WR), hl
        ld      (M_RING_RD), hl
        ret

; ---------------------------------------------------------------- install --

m_install:
        ; App-owned IM2 entry for CH3 (vector 46h). CH3 is still in reset
        ; (ctc_stop_all at boot, SYS_APP_EXEC defensive reset), so publishing
        ; the vector and arming the channel must happen in this order.
        ld      hl, mouse_bit_isr
        ld      (M_IM2_MOUSE_SLOT), hl
        ld      a, M_CH3_MOUSE_CTRL
        out     (CTC_CH3), a
        ld      a, 1                    ; time constant 1: every TRG3 edge
        out     (CTC_CH3), a            ; (0 would mean 256 — v1 wrote it here)
        ret

mouse_bit_isr:
        ; Mouse clock-edge sampler. Plain push/pop only: the keyboard CH2 ISR
        ; owns AF'/HL' and may nest (higher daisy priority). No EI: CH3 is the
        ; lowest priority, nothing can preempt this body.
        ;
        ; Ring wrap: WR is a 16-bit pointer into a 256-byte ring that is NOT
        ; page-aligned (M_RING low byte is nonzero), so the wrap point
        ; M_RING+256 straddles two pages and L alone cannot mark it — the
        ; exact test is H==M_WREND_H && L==M_WREND_L. v1 never wrapped at
        ; all: after 256 edges WR walked straight into the BSS variables
        ; that follow M_RING.
        push    af
        push    hl
        in      a, (PIO_A_DATA)
        ld      hl, (M_RING_WR)
        ld      (hl), a
        inc     hl
        ld      a, h
        sub     M_WREND_H               ; end-of-ring test (see equ block)
        jr      nz, m_isr_wrap_ok
        ld      a, l
        sub     M_WREND_L
        jr      nz, m_isr_wrap_ok
        ld      hl, M_RING
m_isr_wrap_ok:
        ld      (M_RING_WR), hl
        pop     hl
        pop     af
        reti

; Startup line self-test: remask PIO to the mouse layout (PA6/PA7 become
; open-drain drive outputs), release everything, then verify the two
; open-drain drive lines reach their read pins. With a mouse attached the
; short drive pulses are inhibit-class and harmless.
;
; HARD RULE (2026-09-27 hardware lesson): a mode-3 direction word is only
; accepted IMMEDIATELY after a mode-set command (0xCF). A lone mask write
; whose D3-D0=0011 decodes as "interrupt enable/disable" and silently
; changes nothing — v1's bare M_MOUSE_PIO_MASK write left PA6/PA7 as
; inputs, both drive tests read floating lines, and the handshake chain
; failed from there. m_exit's restore already does the full sequence.
m_line_test:
        ld      a, 0xCF                 ; mode 3 set: the NEXT control write
        out     (PIO_A_CTRL), a         ; is consumed as the direction word
        ld      a, M_MOUSE_PIO_MASK     ; in PA0,PA1,PA4,PA5 / out PA2,PA3,PA6,PA7
        out     (PIO_A_CTRL), a
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      b, 0                    ; ~0.9 ms RC settle: the drive lines
m_lt_settle:                            ; rise through the mouse's pull-ups
        djnz    m_lt_settle
        in      a, (PIO_A_DATA)
        and     0x30                    ; PA4/PA5 idle levels
        cp      0x30
        jr      z, m_lt_idle_ok
        ld      hl, m_lt_idle_bad
        call    m_puts
        jr      m_lt_drives
m_lt_idle_ok:
        ld      hl, m_lt_idle_ok_msg
        call    m_puts
m_lt_drives:
        ; Drive PA6 low, expect PA4 low (DATA drive -> DATA read).
        ld      a, 0xBF
        out     (PIO_A_DATA), a
        in      a, (PIO_A_DATA)
        bit     4, a
        ld      hl, m_lt_dat_bad_msg
        jr      nz, m_lt_dat_show
        ld      hl, m_lt_dat_ok
m_lt_dat_show:
        call    m_puts
        ; Drive PA7 low, expect PA5 low (CLK drive -> CLK read).
        ld      a, 0x7F
        out     (PIO_A_DATA), a
        in      a, (PIO_A_DATA)
        bit     5, a
        ld      hl, m_lt_clk_bad_msg
        jr      nz, m_lt_clk_show
        ld      hl, m_lt_clk_ok
m_lt_clk_show:
        call    m_puts
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      hl, m_crlf_str
        jp      m_puts

; Two-phase held-RTS liveness/wiring oracle (v4). The drive self-test only
; proves the board-internal paths PA6->L_DATA->PA4 and PA7->L_CLK->PA5; it
; cannot see what the device pins actually receive. One HELD request-to-send
; per phase, ~200 ms window each (the spec allows the device up to 11 ms to
; answer). Each phase polls only the RELEASED net: the driven net reads back
; our own HCT07 drive, which would fake an instant ack (the P8b emulator
; check caught exactly that).
;
;   Phase 1  PA6 low (L_DATA low, held), PA7 released:
;     correct wiring -> mouse sees RTS -> pulls its CLK (= L_CLK, PA5) low
;     swapped socket -> mouse sees its CLK (L_DATA) held low = inhibit:
;                       it stays silent. No cross-talk.
;   Phase 2  PA7 low (L_CLK low, held), PA6 released:
;     correct wiring -> plain CLK inhibit -> silent.
;     swapped socket -> mouse sees DATA (L_CLK) low + CLK high = RTS ->
;                       pulls its CLK (= L_DATA, PA4) low.
;
; Each exit re-drives CLK low (~0.9 ms) before releasing so a device that
; started answering never begins a host command it will not get. CH3 is
; deliberately not touched: at boot it is not armed yet, and on a P rerun
; the probe's own drive edges landing in E are cosmetic noise.
m_rts_probe:
        ; ---- phase 1: normal-roles RTS (ack expected on CLK, PA5) ----
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      b, 0                    ; ~0.9 ms idle settle
m_rp_s1:
        djnz    m_rp_s1
        ld      a, 0xBF                 ; DATA low, CLK released, HELD
        out     (PIO_A_DATA), a
        ld      hl, 32000               ; ~200 ms ack window
m_rp_w1:
        in      a, (PIO_A_DATA)
        bit     5, a                    ; only the RELEASED CLK net is
        jr      z, m_rp_clk             ; meaningful here: PA4 reads back
        dec     hl                      ; our own DATA drive, not the mouse
        ld      a, h
        or      l
        jr      nz, m_rp_w1
        ; ---- phase 2: mirrored RTS (ack expected on DAT, PA4) ----
        ld      a, 0x7F                 ; CLK low, DATA released, HELD
        out     (PIO_A_DATA), a
        ld      hl, 32000
m_rp_w2:
        in      a, (PIO_A_DATA)
        bit     4, a                    ; only the RELEASED DAT net counts:
        jr      z, m_rp_dat             ; PA5 reads back our own CLK drive
        dec     hl
        ld      a, h
        or      l
        jr      nz, m_rp_w2
        ld      a, 0x7F                 ; abort discipline: fresh inhibit
        out     (PIO_A_DATA), a
        ld      b, 0
m_rp_a0:
        djnz    m_rp_a0
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      hl, m_rp_none_msg
        jp      m_puts
m_rp_clk:
        ld      a, 0x7F
        out     (PIO_A_DATA), a
        ld      b, 0
m_rp_a1:
        djnz    m_rp_a1
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      hl, m_rp_clk_msg
        jp      m_puts
m_rp_dat:
        ld      a, 0x7F
        out     (PIO_A_DATA), a
        ld      b, 0
m_rp_a2:
        djnz    m_rp_a2
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      hl, m_rp_dat_msg
        jp      m_puts

; ------------------------------------------------------------------- pump --

; Drain the raw ring: assemble 11-bit frames, dispatch completed bytes.
m_pump:
        ld      a, (M_BYTE_FLAG)
        or      a
        jr      z, m_pump_bits
        xor     a
        ld      (M_BYTE_FLAG), a
        ld      a, (M_BYTE)
        call    m_byte_dispatch
m_pump_bits:
        ld      hl, (M_RING_RD)
        ld      de, (M_RING_WR)
        or      a
        sbc     hl, de
        ret     z                       ; ring empty
        ld      hl, (M_RING_RD)
        ld      a, (hl)
        ld      d, a                    ; D = raw byte, A is about to be spent
        inc     hl
        ld      a, h
        sub     M_WREND_H               ; same end-of-ring test as the ISR
        jr      nz, m_pump_rd_ok
        ld      a, l
        sub     M_WREND_L
        jr      nz, m_pump_rd_ok
        ld      hl, M_RING
m_pump_rd_ok:
        ld      (M_RING_RD), hl
        ld      a, (M_EDGE_LO)
        inc     a
        ld      (M_EDGE_LO), a          ; diagnostic: raw samples drained
        ld      a, d
        call    m_frame_bit
        jr      m_pump

; Per-bit frame assembler. A = raw PIO port byte from the ring; the mouse
; data bit is PA4. State: 0 wait start, 1-8 data, 9 parity, 10 stop. Each
; branch re-derives the data bit from C explicitly (no cross-branch flag
; survival — the state dispatch's OR/CP would clobber it).
m_frame_bit:
        and     0x10                    ; Z set = data bit 0
        ld      c, a                    ; C: 0x10 or 0x00
        ld      a, (M_TICKS + 0)
        ld      (M_LAST_TICK), a
        ld      a, (M_STATE)
        or      a
        jr      z, m_fb_start
        cp      9
        jr      c, m_fb_data
        jr      z, m_fb_parity
        jr      m_fb_stop

m_fb_start:
        ld      a, c
        or      a
        ret     nz                      ; line high between frames: ignore
        xor     a
        ld      (M_SHIFT), a
        ld      (M_PARITY), a
        ld      a, 0x01
        ld      (M_MASK), a
        ld      a, 1
        ld      (M_STATE), a
        ret

m_fb_data:
        ld      a, c
        or      a                       ; Z = data bit
        ld      a, (M_MASK)             ; one-hot position for this bit
        ld      b, a
        jr      z, m_fb_d0
        ld      a, (M_SHIFT)
        or      b
        ld      (M_SHIFT), a
        ld      a, (M_PARITY)
        xor     1
        ld      (M_PARITY), a
        jr      m_fb_dnext
m_fb_d0:
        ld      a, (M_SHIFT)
        ld      (M_SHIFT), a
m_fb_dnext:
        ld      a, (M_MASK)
        add     a, a                    ; next bit position
        ld      (M_MASK), a
        ld      a, (M_STATE)
        inc     a
        ld      (M_STATE), a
        ret

m_fb_parity:
        ld      a, c
        or      a                       ; Z = parity-bit value
        ld      a, (M_PARITY)
        jr      z, m_fb_p1
        xor     1
m_fb_p1:
        ld      (M_PARITY), a           ; now 1 for a good odd-parity frame
        ld      a, 10
        ld      (M_STATE), a
        ret

m_fb_stop:
        xor     a
        ld      (M_STATE), a
        ld      a, c
        or      a
        jr      z, m_fb_serr            ; stop bit must be 1 (C high -> Z clear)
        ld      a, (M_PARITY)
        cp      1
        jr      nz, m_fb_serr
        ld      a, (M_SHIFT)
        ld      (M_BYTE), a
        ld      a, 1
        ld      (M_BYTE_FLAG), a
        ret
m_fb_serr:
        call    m_err_inc
        xor     a
        ret

; Completed byte dispatch. In handshake mode bytes go to the transcript
; buffer; otherwise they assemble into 3-byte motion packets. The byte rides
; on the stack across every state check (mode/state loads clobber A).
m_byte_dispatch:
        push    af                      ; A = the byte
        ld      a, (M_HS_MODE)
        or      a
        jp      nz, m_hs_collect
        ld      a, (M_PKT_STATE)
        or      a
        jr      z, m_bd_b0
        cp      1
        jr      z, m_bd_b1
        ; state 2: third byte -> packet complete
        pop     af
        ld      (M_PKT + 2), a
        xor     a
        ld      (M_PKT_STATE), a
        jp      m_pkt_commit
m_bd_b0:
        pop     af
        bit     3, a                    ; sync bit must be 1 in packet byte 0
        jr      z, m_bd_sync_err
        ld      (M_PKT + 0), a
        ld      a, 1
        ld      (M_PKT_STATE), a
        ret
m_bd_b1:
        pop     af
        ld      (M_PKT + 1), a
        ld      a, 2
        ld      (M_PKT_STATE), a
        ret
m_bd_sync_err:
        ; entered with the stack already balanced (b0 popped the byte)
        jp      m_err_inc

; Handshake-mode byte sink. The byte is on the stack (pushed by dispatch).
; Drops bytes when the buffer is not expecting any (want == 0), so late
; frames can never wrap the write pointer.
m_hs_collect:
        ld      a, (M_HS_WANT)
        or      a
        jr      z, m_hsc_drop
        pop     af                      ; A = the byte
        push    hl
        ld      hl, (M_HS_PTR)
        ld      (hl), a
        inc     hl
        ld      (M_HS_PTR), hl
        ld      a, (M_HS_WANT)
        dec     a
        ld      (M_HS_WANT), a
        pop     hl
        ret
m_hsc_drop:
        pop     af                      ; discard the byte
        ret

; Commit a completed packet: integrate position, latch display data.
; Note: if packets arrive faster than the main loop prints, intermediate
; deltas are folded into the cumulative position and the display shows the
; latest packet only (buttons are level-state, so nothing is lost there).
m_pkt_commit:
        ld      a, (M_PKT + 1)
        call    m_sext_a
        ld      de, (M_POSX)
        add     hl, de
        ld      (M_POSX), hl
        ld      a, (M_PKT + 2)
        call    m_sext_a
        ld      de, (M_POSY)
        add     hl, de
        ld      (M_POSY), hl
        ld      a, (M_PKT + 0)
        and     0x07
        ld      (M_BTNS), a
        ld      a, 1
        ld      (M_PKT_FLAG), a
        ld      a, (M_TICKS + 0)
        ld      (M_LAST_PKT_TICK), a
        xor     a
        ld      (M_NOSIG), a
        ret

; A = byte -> HL = sign-extended 16-bit.
m_sext_a:
        ld      l, a
        ld      h, 0
        bit     7, a
        ret     z
        ld      h, 0xFF
        ret

; ------------------------------------------------------------ main helpers --

m_heartbeat:
        ld      hl, (M_TICKS)
        ld      de, (M_HB_TICK)
        or      a
        sbc     hl, de
        ret     c                       ; wrap edge: skip this beat
        ld      a, h
        or      a
        jr      nz, m_hb_fire
        ld      a, l
        cp      100
        ret     c
m_hb_fire:
        di                              ; atomic snapshot: the 100 Hz ISR
        ld      hl, (M_TICKS)           ; must not tear the value between
        ld      (M_HB_SNAP), hl         ; the decimal and hex halves
        ei
        ld      hl, m_hb_msg
        call    m_puts
        ld      hl, (M_HB_SNAP)
        call    m_dec_hl
        ld      a, '/'
        call    m_putc
        ld      a, (M_HB_SNAP + 1)      ; reload each byte from memory:
        call    m_hex_a                 ; HL must never cross a syscall.
        ld      a, (M_HB_SNAP)
        call    m_hex_a
        ld      a, ' '
        call    m_putc
        ld      a, 'E'
        call    m_putc
        ld      a, '='
        call    m_putc
        ld      a, (M_EDGE_LO)
        call    m_hex_a
        call    m_crlf
        ld      hl, (M_HB_SNAP)
        ld      (M_HB_TICK), hl
        ret

; No-signal: only meaningful when reporting is on. PS/2 mice are silent when
; idle, so quiet is NOT absence; after 2 s of quiet run a request-to-send
; pulse and only report absence when the device fails to answer it.
m_nosignal:
        ld      a, (M_REPORTING)
        or      a
        ret     z
        ld      a, (M_NOSIG)
        or      a
        ret     nz
        ld      a, (M_TICKS + 0)
        ld      b, a
        ld      a, (M_LAST_PKT_TICK)
        ld      c, a
        ld      a, b
        sub     c
        cp      200                     ; 2 s at 100 Hz (mod-256 safe)
        ret     c
        call    m_probe_present
        jr      c, m_ns_present
        ; absent: print once and latch NOSIG; data packets clear it on commit
        ld      a, (M_TICKS + 0)
        ld      (M_LAST_PKT_TICK), a
        ld      hl, m_nosig_msg
        call    m_puts
        ld      a, 1
        ld      (M_NOSIG), a
        ret
m_ns_present:
        ; present: resync the quiet window — otherwise the next main-loop
        ; pass would RTS-hammer the mouse every iteration until data flows
        ld      a, (M_TICKS + 0)
        ld      (M_LAST_PKT_TICK), a
        ret

; RTS pulse: CLK low (inhibit ~0.9 ms), DATA low, release CLK; a connected
; mouse must pull CLK low within 10 ms per spec, but measured devices can
; take 27-200 ms, so the window matches m_tx_rts. Carry set = present. Aborts
; with a fresh inhibit so the device never starts a host command it will not
; get. Interrupts stay on the whole time: CH3 is reset here, and CH0/CH2 must
; keep the tick and keyboard alive through the up-to-200 ms probe.
m_probe_present:
        ld      a, CTC_CHANNEL_RESET
        out     (CTC_CH3), a
        ld      a, 0x7F
        out     (PIO_A_DATA), a
        ld      b, 0
m_pp_inh:
        djnz    m_pp_inh
        ld      a, 0xBF
        out     (PIO_A_DATA), a
        ld      hl, 32000
m_pp_wait:
        in      a, (PIO_A_DATA)
        bit     5, a
        jr      z, m_pp_found
        dec     hl
        ld      a, h
        or      l
        jr      nz, m_pp_wait
        ; absent: abort the RTS cleanly
        ld      a, 0x7F
        out     (PIO_A_DATA), a
        ld      b, 0
m_pp_ab:
        djnz    m_pp_ab
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        call    m_ctc3_arm
        or      a
        ret
m_pp_found:
        ld      a, 0x7F
        out     (PIO_A_DATA), a
        ld      b, 0
m_pp_ab2:
        djnz    m_pp_ab2
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        call    m_ctc3_arm
        scf
        ret

; ---------------------------------------------------------------- handshake --

; FF -> expect FA AA 00, then F4 -> expect FA. Transcript goes to serial.
; m_tx_byte re-arms CH3 on every exit path, so no extra arming happens here
; (a second arm could land mid-stream and swallow the device's first clocks).
m_handshake:
        xor     a
        ld      (M_REPORTING), a
        ld      (M_NOSIG), a
        ld      (M_HS_MODE), a          ; no stale collector from an old phase
        ld      hl, m_hs_msg
        call    m_puts
        ld      a, 0xFF
        call    m_putc
        call    m_crlf
        ld      a, 0xFF
        call    m_tx_byte
        jr      c, m_hs_tx_ok
        call    m_tx_fail_print
        ret
m_hs_tx_ok:
        ld      a, 3
        ld      (M_HS_WANT), a
        ld      hl, M_HS_BUF
        ld      (M_HS_PTR), hl
        ld      a, 1
        ld      (M_HS_MODE), a
        ld      de, M_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      a, (M_TICKS + 0)
        add     a, 200                  ; 2.0 s deadline (low byte, mod 256):
                                        ; FA follows TX immediately, but the
                                        ; BAT before AA 00 is spec'd 500-900 ms
                                        ; — 1.2 s left slow devices no margin
        ld      (M_HS_DL), a
m_hs_wait3:
        call    m_pump
        ld      a, (M_HS_WANT)
        or      a
        jr      z, m_hs_got3
        ld      de, M_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      a, (M_TICKS + 0)
        ld      hl, M_HS_DL
        sub     (hl)
        cp      128
        jr      c, m_hs_dead
        jr      m_hs_wait3
m_hs_dead:
        ; Timeout dump (v4.2): the raw TIMEOUT line said nothing about WHY.
        ; This prints the live line states (is the device HOLDING CLK low
        ; right now = stuck about-to-transmit, or silent = gave up), the raw
        ; edge count drained during the window, and how many handshake bytes
        ; arrived. RX=2 (FA only) means the window expired mid-BAT — a slow
        ; device, not a dead one; RX=3 with E frozen near 0 means the device
        ; ACKed our byte and then never transmitted at all.
        ld      hl, m_hs_timeout_msg    ; "HS: TIMEOUT (CLK="
        call    m_puts
        in      a, (PIO_A_DATA)
        bit     5, a
        jr      z, m_hs_d_clkl
        ld      a, 'H'
        jr      m_hs_d_clkp
m_hs_d_clkl:
        ld      a, 'L'
m_hs_d_clkp:
        call    m_putc
        ld      hl, m_hs_d_dat_msg
        call    m_puts
        in      a, (PIO_A_DATA)
        bit     4, a
        jr      z, m_hs_d_datl
        ld      a, 'H'
        jr      m_hs_d_datp
m_hs_d_datl:
        ld      a, 'L'
m_hs_d_datp:
        call    m_putc
        ld      hl, m_hs_d_e_msg
        call    m_puts
        ld      a, (M_EDGE_LO)
        call    m_hex_a
        ld      hl, m_hs_d_rx_msg
        call    m_puts
        ld      a, (M_HS_WANT)
        add     a, '0'
        call    m_putc
        ld      a, ')'
        call    m_putc
        call    m_crlf
        xor     a
        ld      (M_HS_MODE), a
        ret
m_hs_got3:
        ld      a, 3
        call    m_hs_print_bytes
        ld      a, (M_HS_BUF + 0)
        cp      0xFA
        jr      nz, m_hs_bad
        ld      a, (M_HS_BUF + 1)
        cp      0xAA
        jr      nz, m_hs_bad
        ld      a, (M_HS_BUF + 2)
        or      a
        jr      nz, m_hs_bad
        ld      hl, m_hs_reset_ok
        call    m_puts
        jr      m_hs_enable
m_hs_bad:
        ld      hl, m_hs_reset_bad
        call    m_puts
        xor     a
        ld      (M_HS_MODE), a
        ret
m_hs_enable:
        ld      hl, m_hs_f4_msg
        call    m_puts
        ld      a, 0xF4
        call    m_tx_byte
        jr      c, m_hs_en_tx_ok
        call    m_tx_fail_print
        xor     a
        ld      (M_HS_MODE), a
        ret
m_hs_en_tx_ok:
        ld      a, 1
        ld      (M_HS_WANT), a
        ld      hl, M_HS_BUF
        ld      (M_HS_PTR), hl
        ld      de, M_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      a, (M_TICKS + 0)
        add     a, 30                   ; 0.3 s deadline
        ld      (M_HS_DL), a
m_hs_wait1:
        call    m_pump
        ld      a, (M_HS_WANT)
        or      a
        jr      z, m_hs_got1
        ld      de, M_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      a, (M_TICKS + 0)
        ld      hl, M_HS_DL
        sub     (hl)
        cp      128
        jp      c, m_hs_dead
        jr      m_hs_wait1
m_hs_got1:
        ld      a, 1
        call    m_hs_print_bytes
        ld      a, (M_HS_BUF + 0)
        cp      0xFA
        jr      nz, m_hs_en_bad
        ld      a, 1
        ld      (M_REPORTING), a
        ld      a, (M_TICKS + 0)
        ld      (M_LAST_PKT_TICK), a
        ld      hl, m_hs_reporting
        call    m_puts
        jr      m_hs_done
m_hs_en_bad:
        ld      hl, m_hs_en_fail
        call    m_puts
m_hs_done:
        xor     a
        ld      (M_HS_MODE), a
        ret

; A = number of collected bytes to show from M_HS_BUF.
m_hs_print_bytes:
        push    af
        ld      hl, m_hs_rx_msg
        call    m_puts
        pop     af
        ld      b, a
        ld      hl, M_HS_BUF
m_hspb_loop:
        ld      a, ' '
        call    m_putc
        ld      a, (hl)
        push    hl
        call    m_hex_a
        pop     hl
        inc     hl
        djnz    m_hspb_loop
        jp      m_crlf

; --------------------------------------------------------------- transmit --

; Bit-banged host-to-device byte transmit. A = byte. Carry set on success.
; Sequence: reset CH3 (its counter would count our own clock edges), drain
; the ring, inhibit (CLK low ~0.9 ms), request-to-send (DATA low, release
; CLK), wait for the device to take CLK low, then set each of the 11 bits
; (start 0, 8 data LSB first, odd parity, stop 1) on the falling edge; the
; device samples on the rising edge and ACKs by pulling DATA low after stop.
; D carries the current PIO output-register image; the keyboard drive lines
; PA2/PA3 stay high throughout. Interrupts remain enabled (CH0/CH2 only;
; CH3 is reset) — an ISR body costs at most ~10 us against a >=15 us half
; clock at 7.3728 MHz, so it can stretch a wait but never violate the protocol.
m_tx_byte:
        push    bc                      ; B is about to become the inhibit-
        push    de                      ; delay DJNZ counter and A is clobbered
        push    hl                      ; by the OUTs, so the byte is parked on
        push    af                      ; stack TOP (v4.1 fix: `ld b, a` +
        ld      a, CTC_CHANNEL_RESET    ; `ld b, 0` meant the host always
        out     (CTC_CH3), a            ; transmitted 0x00 with perfect framing
        call    m_ring_clear            ; — never seen before because the RTS
        ; inhibit: CLK (PA7) low               window failed earlier and no probe
        ld      d, 0x7F                 ; modeled a clocking device)
        ld      a, d
        out     (PIO_A_DATA), a
        ld      b, 0
m_tx_inh:
        djnz    m_tx_inh                ; ~0.45 ms at 7.3728 MHz (still >> the
                                        ; 60 us minimum inhibit)
        pop     af                      ; the parked byte back (AF was pushed
        ld      b, a                    ; last, so it is the first word out)
        ; request-to-send: DATA (PA6) low, CLK released
        ld      d, 0xBF
        ld      a, d
        out     (PIO_A_DATA), a
        ld      a, 1                    ; TX stage trace: 1 = waiting for the
        ld      (M_TX_STAGE), a         ; device to pull CLK low (no RTS ack)
        ; wait for the device to pull CLK (PA5) low. Spec allows the device
        ; 11 ms, but the RTS probe measured THIS mouse acking somewhere in
        ; 27-200 ms, so the window must match the probe's 200 ms (27 ms here
        ; was the v4 TX FAIL root cause: the ack landed after the window).
        ld      hl, 32000
m_tx_rts:
        in      a, (PIO_A_DATA)
        bit     5, a
        jr      z, m_tx_start
        dec     hl
        ld      a, h
        or      l
        jr      nz, m_tx_rts
        jp      m_tx_fail
m_tx_start:
        ; CLK is low and DATA is low: start bit is already on the wire.
        ld      a, 2                    ; 2 = device pulled CLK but never clocked
        ld      (M_TX_STAGE), a
        call    m_tx_wait_rise          ; device samples the start bit
        jp      c, m_tx_fail            ; (jr out of range since the stage trace)
        ld      c, 0x01                 ; data bit mask, LSB first
        ld      e, 0                    ; odd-parity accumulator
m_tx_dbit:
        ld      a, 3                    ; 3 = clock lost during data bits
        ld      (M_TX_STAGE), a
        call    m_tx_wait_fall
        jp      c, m_tx_fail
        ld      a, b
        and     c
        jr      z, m_tx_dzero
        ld      a, d
        or      0x40                    ; drive 1 = release the open-drain line
        jr      m_tx_dset
m_tx_dzero:
        ld      a, d
        and     0xBF                    ; drive 0 = pull the line low
m_tx_dset:
        out     (PIO_A_DATA), a
        ld      d, a
        call    m_tx_wait_rise          ; device samples this bit
        jr      c, m_tx_fail
        ld      a, b
        and     c
        jr      z, m_tx_px0
        ld      a, e
        xor     1
        jr      m_tx_px1
m_tx_px0:
        ld      a, e
m_tx_px1:
        ld      e, a
        ld      a, c
        add     a, a                    ; next bit position
        ld      c, a
        jr      nz, m_tx_dbit
        ; parity bit = NOT(odd-parity-of-data)
        ld      a, 4                    ; 4 = clock lost at parity/stop
        ld      (M_TX_STAGE), a
        call    m_tx_wait_fall
        jr      c, m_tx_fail
        ld      a, e
        or      a
        jr      z, m_tx_par1
        ld      a, d
        and     0xBF
        jr      m_tx_parg
m_tx_par1:
        ld      a, d
        or      0x40
m_tx_parg:
        out     (PIO_A_DATA), a
        ld      d, a
        call    m_tx_wait_rise
        jr      c, m_tx_fail
        ; stop bit = 1 (release DATA)
        call    m_tx_wait_fall
        jr      c, m_tx_fail
        ld      a, d
        or      0x40
        out     (PIO_A_DATA), a
        ld      d, a
        call    m_tx_wait_rise          ; device samples stop
        jr      c, m_tx_fail
        ; acknowledge: the device pulls DATA (PA4) low, then releases
        ld      a, 5                    ; 5 = byte fully sent, no device ACK
        ld      (M_TX_STAGE), a
        ld      hl, 32000
m_tx_ack:
        in      a, (PIO_A_DATA)
        bit     4, a
        jr      z, m_tx_ackd
        dec     hl
        ld      a, h
        or      l
        jr      nz, m_tx_ack
        jr      m_tx_fail
m_tx_ackd:
        ld      hl, 32000
m_tx_rel:
        ld      a, 6                    ; 6 = ACK seen but device held the lines
        ld      (M_TX_STAGE), a
        in      a, (PIO_A_DATA)
        and     0x30
        cp      0x30
        jr      z, m_tx_done
        dec     hl
        ld      a, h
        or      l
        jr      nz, m_tx_rel
        jr      m_tx_fail
m_tx_done:
        xor     a                       ; success: the stage trace is n/a
        ld      (M_TX_STAGE), a
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        scf
        jr      m_tx_out
m_tx_fail:
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        or      a
m_tx_out:
        push    af
        call    m_ctc3_arm
        call    m_ring_clear
        pop     af
        pop     hl
        pop     de
        pop     bc
        ret

; Stage-specific TX failure text (v4.2). m_tx_byte records which wait failed
; in M_TX_STAGE; both handshake fail paths print through here so "TX FAIL"
; names the exact phase that died instead of a generic message.
m_tx_fail_print:
        ld      hl, m_hs_txfail_msg     ; "HS: TX FAIL: "
        call    m_puts
        ld      a, (M_TX_STAGE)
        or      a
        ld      hl, m_txs0_msg
        jr      z, m_tfp_pr
        cp      1
        ld      hl, m_txs1_msg
        jr      z, m_tfp_pr
        cp      2
        ld      hl, m_txs2_msg
        jr      z, m_tfp_pr
        cp      3
        ld      hl, m_txs3_msg
        jr      z, m_tfp_pr
        cp      4
        ld      hl, m_txs4_msg
        jr      z, m_tfp_pr
        cp      5
        ld      hl, m_txs5_msg
        jr      z, m_tfp_pr
        ld      hl, m_txs6_msg
m_tfp_pr:
        call    m_puts
        ret

; Clock-phase waits. Carry SET = timeout (~200 ms — same rationale as
; m_tx_rts: a slow device must never lose the byte); carry CLEAR = edge
; seen. Every caller does `jr c, m_tx_fail`, i.e. fail on timeout. (v4.1
; fix: the two exits were INVERTED — a device that actually generated the
; clock would have failed TX at its very first edge. Never caught before
; because no probe modeled a clocking device, and on hardware the too-short
; RTS window always failed before the first edge arrived.)
m_tx_wait_fall:
        ld      hl, 32000
m_twf:
        in      a, (PIO_A_DATA)
        bit     5, a
        jr      z, m_twf_ok
        dec     hl
        ld      a, h
        or      l
        jr      nz, m_twf
        scf                             ; timeout
        ret
m_twf_ok:
        or      a                       ; falling edge seen
        ret

m_tx_wait_rise:
        ld      hl, 32000
m_twr:
        in      a, (PIO_A_DATA)
        bit     5, a
        jr      nz, m_twr_ok
        dec     hl
        ld      a, h
        or      l
        jr      nz, m_twr
        scf                             ; timeout
        ret
m_twr_ok:
        or      a                       ; rising edge seen
        ret

m_ctc3_arm:
        push    af
        ld      a, M_CH3_MOUSE_CTRL
        out     (CTC_CH3), a
        ld      a, 1                    ; TC 1 per TRG3 edge (0 = 256, v1 bug)
        out     (CTC_CH3), a
        pop     af
        ret

m_ring_clear:
        push    hl
        ld      hl, M_RING
        ld      (M_RING_WR), hl
        ld      (M_RING_RD), hl
        pop     hl
        ret

; ------------------------------------------------------------------ print --

m_puts:
        ld      a, (hl)
        or      a
        ret     z
        push    hl
        ld      e, a
        ld      a, SYS_DEBUG_PUTC
        rst     0x08
        pop     hl
        inc     hl
        jr      m_puts

; A = byte to serial (E is the ABI argument).
m_putc:
        push    af
        ld      e, a
        ld      a, SYS_DEBUG_PUTC
        rst     0x08
        pop     af
        ret

m_crlf:
        ld      a, 13
        call    m_putc
        ld      a, 10
        jp      m_putc

; A = byte, two hex digits.
m_hex_a:
        push    bc
        push    de
        ld      c, a
        and     0x0F
        ld      d, a
        ld      a, c
        and     0xF0
        ld      e, a
        ld      b, 0
m_hx_h:
        ld      a, e
        or      a
        jr      z, m_hx_hd
        sub     16
        ld      e, a
        inc     b
        jr      m_hx_h
m_hx_hd:
        ld      a, b
        call    m_hex_digit
        ld      a, d
        call    m_hex_digit
        pop     de
        pop     bc
        ret

m_hex_digit:
        and     0x0F
        cp      10
        jr      c, m_hxd
        add     a, 7
m_hxd:
        add     a, '0'
        jp      m_putc

; HL unsigned -> decimal, leading zeros suppressed (0 prints as "0").
m_dec_hl:
        push    bc
        push    de
        ld      c, 0                    ; C = digit printed yet
        ld      de, 10000
        call    m_dec_dig
        ld      de, 1000
        call    m_dec_dig
        ld      de, 100
        call    m_dec_dig
        ld      de, 10
        call    m_dec_dig
        ld      a, l
        add     a, '0'
        call    m_putc
        pop     de
        pop     bc
        ret
m_dec_dig:
        ; HL / DE -> print quotient digit (suppress leading zeros), HL = rest.
        ; Invariant: HL < 10*DE at entry (digit fits in one ASCII char).
        push    hl
        ld      b, '0' - 1
m_dd_l:
        inc     b
        or      a
        sbc     hl, de
        jr      nc, m_dd_l
        add     hl, de                  ; restore remainder
        ld      a, b
        cp      '0'
        jr      nz, m_dd_pr
        ld      a, c
        or      a
        ld      a, b                ; digit back into A: m_dd_pr prints A,
        jr      nz, m_dd_pr         ; and on this path A still holds C's
        pop     hl                  ; value (1). LD never touches flags, so
        ret                             ; the JR NZ below still tests the OR.
m_dd_pr:
        ld      c, 1
        push    hl                      ; remainder must survive the syscall
        push    bc
        ld      e, a
        ld      a, SYS_DEBUG_PUTC
        rst     0x08
        pop     bc
        pop     hl                      ; remainder back into HL...
        pop     af                      ; ...discard the pre-loop copy. This
        ret                             ; MUST be pop af: a second pop hl would
                                        ; overwrite HL with the full original
                                        ; value, the next digit's division
                                        ; would run with HL >= 10*DE and print
                                        ; garbage (the v2 heartbeat garble).

; A signed byte -> "-n" / "n" (via the 16-bit path).
m_print_signed8:
        call    m_sext_a
        ex      de, hl
        ; fall through
; DE signed 16-bit -> "-n" / "n".
m_print_signed16:
        bit     7, d
        jr      z, m_ps16_pos
        push    af
        ld      a, '-'
        call    m_putc
        pop     af
        xor     a
        sub     e
        ld      e, a
        ld      a, 0
        sbc     a, d
        ld      d, a
m_ps16_pos:
        ld      h, d
        ld      l, e
        jp      m_dec_hl

; Packet line: DX=+n DY=-n B=LMR P=x,y[ OVF]
m_show_packet:
        ld      hl, m_dx_msg
        call    m_puts
        ld      a, (M_PKT + 1)
        call    m_print_signed8
        ld      hl, m_dy_msg
        call    m_puts
        ld      a, (M_PKT + 2)
        call    m_print_signed8
        ld      hl, m_b_msg
        call    m_puts
        ld      a, (M_BTNS)
        and     0x01
        ld      a, '-'
        jr      z, m_sp_b1
        ld      a, 'L'
m_sp_b1:
        call    m_putc
        ld      a, (M_BTNS)
        and     0x02
        ld      a, '-'
        jr      z, m_sp_b2
        ld      a, 'M'
m_sp_b2:
        call    m_putc
        ld      a, (M_BTNS)
        and     0x04
        ld      a, '-'
        jr      z, m_sp_b3
        ld      a, 'R'
m_sp_b3:
        call    m_putc
        ld      hl, m_p_msg
        call    m_puts
        ld      de, (M_POSX)
        call    m_print_signed16
        ld      a, ','
        call    m_putc
        ld      de, (M_POSY)
        call    m_print_signed16
        ld      a, (M_PKT + 0)
        and     0xC0
        jr      z, m_sp_eol
        ld      hl, m_ovf_msg
        call    m_puts
m_sp_eol:
        jp      m_crlf

m_err_inc:
        push    hl
        ld      hl, (M_ERRS)
        inc     hl
        ld      (M_ERRS), hl
        pop     hl
        ret

; ------------------------------------------------------------------- exit --

m_exit:
        ld      a, CTC_CHANNEL_RESET
        out     (CTC_CH3), a
        ; restore the keyboard's PIO configuration
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      a, 0xCF
        out     (PIO_A_CTRL), a
        ld      a, M_KBD_PIO_MASK
        out     (PIO_A_CTRL), a
        ld      a, 0x07
        out     (PIO_A_CTRL), a
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      hl, m_bye_msg
        call    m_puts
        ; The IM2 slot 46h keeps pointing here; CH3 is reset so it cannot
        ; fire, and SYS_APP_EXEC defensively resets CH1/CH3 before the next
        ; application anyway.
        ld      a, SYS_APP_EXIT
        rst     0x08
m_exit_halt:
        jr      m_exit_halt

; ----------------------------------------------------------------- strings --

m_banner:
        defm    "MOUSE PROBE v4.2 (serial only). R=re-handshake P=RTS probe Q=quit"
        defb    13, 10, 0
m_crlf_str:
        defb    13, 10, 0
m_lt_idle_ok_msg:
        defm    "LINE: idle levels high"
        defb    13, 10, 0
m_lt_idle_bad:
        defm    "LINE: idle LOW (wiring/pull-up?)"
        defb    13, 10, 0
m_lt_dat_ok:
        defm    "LINE: DAT drive PA6 -> read PA4 OK"
        defb    13, 10, 0
m_lt_dat_bad_msg:
        defm    "LINE: DAT drive PA6 -/-> PA4 BROKEN"
        defb    13, 10, 0
m_lt_clk_ok:
        defm    "LINE: CLK drive PA7 -> read PA5 OK"
        defb    13, 10, 0
m_lt_clk_bad_msg:
        defm    "LINE: CLK drive PA7 -/-> PA5 BROKEN"
        defb    13, 10, 0
m_rp_clk_msg:
        defm    "RTS: ack on CLK = wiring normal, device ALIVE"
        defb    13, 10, 0
m_rp_dat_msg:
        defm    "RTS: ack on DAT = socket CLK/DATA SWAPPED, device alive"
        defb    13, 10, 0
m_rp_none_msg:
        defm    "RTS: no ack (200 ms x2) = device silent on both lines"
        defb    13, 10, 0
m_rts_key_msg:
        defm    "P: RTS probe"
        defb    13, 10, 0
m_hs_msg:
        defm    "HS: TX FF"
        defb    13, 10, 0
m_hs_txfail_msg:
        defm    "HS: TX FAIL: "
        defb    0
m_txs0_msg:
        defm    "S0 (?)"
        defb    13, 10, 0
m_txs1_msg:
        defm    "S1 no RTS ack (device silent 200ms)"
        defb    13, 10, 0
m_txs2_msg:
        defm    "S2 acked RTS but never clocked"
        defb    13, 10, 0
m_txs3_msg:
        defm    "S3 clock lost mid-byte"
        defb    13, 10, 0
m_txs4_msg:
        defm    "S4 clock lost at parity/stop"
        defb    13, 10, 0
m_txs5_msg:
        defm    "S5 byte sent, no device ACK"
        defb    13, 10, 0
m_txs6_msg:
        defm    "S6 acked but device held the lines"
        defb    13, 10, 0
m_hs_timeout_msg:
        defm    "HS: TIMEOUT (CLK="
        defb    0
m_hs_d_dat_msg:
        defm    " DAT="
        defb    0
m_hs_d_e_msg:
        defm    " E="
        defb    0
m_hs_d_rx_msg:
        defm    " RX="
        defb    0
m_hs_rx_msg:
        defm    "HS: RX"
        defb    0
m_hs_reset_ok:
        defm    "HS: RESET OK (AA 00)"
        defb    13, 10, 0
m_hs_reset_bad:
        defm    "HS: RESET BAD"
        defb    13, 10, 0
m_hs_f4_msg:
        defm    "HS: TX F4"
        defb    13, 10, 0
m_hs_reporting:
        defm    "HS: REPORTING ON"
        defb    13, 10, 0
m_hs_en_fail:
        defm    "HS: ENABLE FAIL"
        defb    13, 10, 0
m_hb_msg:
        defm    "TICK="
        defb    0
m_nosig_msg:
        defm    "NO SIGNAL (2s quiet, RTS unanswered). R to re-handshake"
        defb    13, 10, 0
m_dx_msg:
        defm    "DX="
        defb    0
m_dy_msg:
        defm    " DY="
        defb    0
m_b_msg:
        defm    " B="
        defb    0
m_p_msg:
        defm    " P="
        defb    0
m_ovf_msg:
        defm    " OVF"
        defb    0
m_bye_msg:
        defm    "MOUSE: bye"
        defb    13, 10, 0
m_hs_key_msg:
        defm    "MOUSE: re-handshake"
        defb    13, 10, 0
