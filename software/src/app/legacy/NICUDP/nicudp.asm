; NICUDP — W5100S UDP echo server (SLOT1, ports 50h-53h, socket 0).
;
; NICTCP proves the TCP data path; NICUDP proves the UDP path, which is
; distinct: connectionless, with an 8-byte packet header in the RX buffer
; (peer IP[4] + peer port[2] + payload length[2]) that must be read and
; skipped before the payload. It runs a UDP echo server on socket 0 that
; replies to every datagram with the same payload sent back to the sender.
;
;   1. Soft reset, set the network info (SHAR/SIPR/SUBR/GAR), wait for link.
;   2. Open socket 0 as UDP on the listen port.
;   3. Loop: when RX_RSR > 0, read the 8-byte header (peer IP/port/len),
;      read the payload from the RX buffer, write it back to the TX buffer,
;      and SEND to the peer.
;
; To test: send a UDP datagram to <Z80-IP>:<port> (e.g. with a UDP tool or
; `nc -u`); the same bytes come back. RESULT stays "RUN" until at least one
; datagram has been echoed, then flips to PASS. Press a key to stop.
;
; Network config is static. Edit the constants to match your LAN. Default
; 192.168.1.200/24, gw 192.168.1.1, port 2324.

        include "../../common/abi.inc"
        include "../../common/errors.inc"
        include "../../common/hw.inc"

        org     APP_LOAD_BASE

; --- network configuration (edit to match your LAN) ------------------------
NET_IP0:        equ     192
NET_IP1:        equ     168
NET_IP2:        equ     1
NET_IP3:        equ     200
NET_SUB0:       equ     255
NET_SUB1:       equ     255
NET_SUB2:       equ     255
NET_SUB3:       equ     0
NET_GW0:        equ     192
NET_GW1:        equ     168
NET_GW2:        equ     1
NET_GW3:        equ     1
NET_MAC0:       equ     0x00
NET_MAC1:       equ     0x08
NET_MAC2:       equ     0xDC
NET_MAC3:       equ     0x12
NET_MAC4:       equ     0x22
NET_MAC5:       equ     0x12
LISTEN_PORT:    equ     2324
LISTEN_PORT_LO: equ     (LISTEN_PORT & 0xFF)
LISTEN_PORT_HI: equ     (LISTEN_PORT / 256)
TXMEM_SIZE:     equ     0x02
RXMEM_SIZE:     equ     0x02

; Socket-0 register offsets (block 0x0400).
S0_MR:          equ     0x0400
S0_CR:          equ     0x0401
S0_IR:          equ     0x0402
S0_SR:          equ     0x0403
S0_PORT0:       equ     0x0404
S0_PORT1:       equ     0x0405
S0_DIPR0:       equ     0x040C
S0_DIPR1:       equ     0x040D
S0_DIPR2:       equ     0x040E
S0_DIPR3:       equ     0x040F
S0_DPORT0:      equ     0x0410
S0_DPORT1:      equ     0x0411
S0_TXMEM:       equ     0x041F
S0_RXMEM:       equ     0x041E
S0_TXFSR0:      equ     0x0420
S0_TXFSR1:      equ     0x0421
S0_TXRD0:       equ     0x0422
S0_TXRD1:       equ     0x0423
S0_TXWR0:       equ     0x0424
S0_TXWR1:       equ     0x0425
S0_RXRSR0:      equ     0x0426
S0_RXRSR1:      equ     0x0427
S0_RXRD0:       equ     0x0428
S0_RXRD1:       equ     0x0429
S0_RXWR0:       equ     0x042A
S0_RXWR1:       equ     0x042B

; Socket protocol / command / interrupt / status constants.
SN_MR_UDP:      equ     0x02
SN_CR_OPEN:     equ     0x01
SN_CR_CLOSE:    equ     0x10
SN_CR_SEND:     equ     0x20
SN_CR_RECV:     equ     0x40
SN_IR_SENDOK:   equ     0x10
SN_IR_TIMEOUT:  equ     0x08
SOCK_CLOSED:    equ     0x00
SOCK_UDP:       equ     0x22

; TX/RX buffer base addresses (socket 0 is the first block).
TXBUF_BASE:     equ     0x4000
RXBUF_BASE:     equ     0x6000

; Common register offsets not in hw.inc.
NIC_REG_GAR:    equ     0x0001
NIC_REG_SUBR:   equ     0x0005
NIC_REG_SIPR:   equ     0x000F

app_nicudp:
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
        ld      a, (NIC_VERRD)
        cp      NIC_VERR_VALUE
        jp      nz, nic_result

        ; Set socket 0 buffer sizes before opening.
        ld      hl, S0_TXMEM
        call    nic_set_ar
        ld      a, TXMEM_SIZE
        out     (NIC_IDM_DR), a
        ld      hl, S0_RXMEM
        call    nic_set_ar
        ld      a, RXMEM_SIZE
        out     (NIC_IDM_DR), a

        ; Set the network info: SHAR, SIPR, SUBR, GAR.
        call    net_set_info

        ; Print the configured IP.
        call    line_reset
        ld      hl, msg_ip
        call    line_str
        ld      a, NET_IP0
        call    line_dec
        ld      hl, msg_dot
        call    line_str
        ld      a, NET_IP1
        call    line_dec
        ld      hl, msg_dot
        call    line_str
        ld      a, NET_IP2
        call    line_dec
        ld      hl, msg_dot
        call    line_str
        ld      a, NET_IP3
        call    line_dec
        call    line_flush
        ld      a, '2'
        call    g_dbg

        ; Wait for the PHY link (up to ~5 s).
        call    line_reset
        ld      hl, msg_link
        call    line_str
        ld      b, 50
nic_link_wait:
        ld      hl, NIC_REG_PHYSR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PHYSRD), a
        ld      a, (NIC_PHYSRD)
        bit     0, a
        jr      nz, nic_link_up
        ld      a, 1
        call    g_wait
        djnz    nic_link_wait
nic_link_up:
        ld      a, (NIC_PHYSRD)
        bit     0, a
        jr      nz, nic_link_ok
        ld      hl, msg_nolink
        call    line_str
        call    line_flush
        jp      nic_result
nic_link_ok:
        ld      hl, msg_linkup
        call    line_str
        call    line_flush
        ld      a, '3'
        call    g_dbg

        ; Open socket 0 as UDP on the listen port.
        ld      hl, S0_MR
        call    nic_set_ar
        ld      a, SN_MR_UDP
        out     (NIC_IDM_DR), a
        ld      hl, S0_PORT0
        call    nic_set_ar
        ld      a, LISTEN_PORT_LO
        out     (NIC_IDM_DR), a
        ld      hl, S0_PORT1
        call    nic_set_ar
        ld      a, LISTEN_PORT_HI
        out     (NIC_IDM_DR), a
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_OPEN
        out     (NIC_IDM_DR), a
        call    cr_wait
        ld      a, '4'
        call    g_dbg

        call    line_reset
        ld      hl, msg_listen
        call    line_str
        call    line_flush
        ld      a, '5'
        call    g_dbg

        ; --- Main serve loop ----------------------------------------------
nic_loop:
        ; Check for a key to exit.
        ld      a, SYS_CONSOLE_POLL
        rst     0x08
        or      a
        jp      nz, nic_exit

        ; Read the socket status.
        ld      hl, S0_SR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_SR), a
        ld      a, (NIC_SR)
        cp      SOCK_UDP
        jp      nz, nic_loop_poll

        ; Read RX_RSR (16-bit, hi then lo).
        ld      hl, S0_RXRSR0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_RSRH), a
        ld      hl, S0_RXRSR1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_RSRLO), a
        ld      a, (NIC_RSRH)
        ld      hl, (NIC_RSRLO)
        ld      b, l
        or      b
        jp      z, nic_loop_poll

        ; Read the 8-byte UDP header: peer IP[4] + peer port[2] + len[2].
        call    udp_read_header
        ; payload length (bytes 6-7, big-endian), capped at 255.
        ld      a, (NIC_PLENH)
        or      a
        jr      nz, udp_len_hi
        ld      a, (NIC_PLENL)
        cp      0xFF
        jr      c, udp_len_ok
        ld      a, 0xFF
udp_len_hi:
        ld      a, 0xFF
udp_len_ok:
        ld      (NIC_RXLEN), a
        ; Read the payload from the RX buffer into NIC_RDBUF.
        call    rx_read
        ; Echo it back to the peer.
        call    udp_send
        ; Mark that we echoed at least one datagram.
        ld      a, 1
        ld      (NIC_ECHOED), a
        jp      nic_loop

nic_loop_poll:
        ld      a, 1
        call    g_wait
        jp      nic_loop

nic_exit:
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_CLOSE
        out     (NIC_IDM_DR), a
        call    cr_wait
        call    line_reset
        ld      hl, msg_closed
        call    line_str
        call    line_flush

nic_result:
        call    line_reset
        ld      hl, msg_result
        call    line_str
        ld      a, (NIC_ECHOED)
        or      a
        jp      nz, nic_pass
        ld      hl, msg_run
        jp      nic_result_show
nic_pass:
        ld      hl, msg_pass
nic_result_show:
        call    line_str
        call    line_flush
        jp      g_exit

; --- indirect-window helpers -----------------------------------------------

; HL = W5100S register offset. Clobbers A only.
nic_set_ar:
        ld      a, h
        out     (NIC_IDM_ARH), a
        ld      a, l
        out     (NIC_IDM_ARL), a
        ret

; --- network info setup ----------------------------------------------------
net_set_info:
        ld      hl, NIC_REG_SHAR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0600
        ld      hl, nic_mac
        otir
        ld      hl, NIC_REG_SIPR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0400
        ld      hl, nic_ip
        otir
        ld      hl, NIC_REG_SUBR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0400
        ld      hl, nic_sub
        otir
        ld      hl, NIC_REG_GAR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0400
        ld      hl, nic_gw
        otir
        ret

; --- Sn_CR wait ------------------------------------------------------------
cr_wait:
        ld      hl, S0_CR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        or      a
        ret     z
        jr      cr_wait

; --- UDP header read -------------------------------------------------------
; Reads the 8-byte UDP header from the RX buffer (peer IP[4], peer port[2],
; len[2]) and advances RX_RD by 8. Stores peer IP in NIC_PEERIP, peer port in
; NIC_PEERPORT, and payload length in NIC_PLENH/NIC_PLENL.
udp_read_header:
        ld      hl, S0_RXRD0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRH), a
        ld      hl, S0_RXRD1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRLO), a
        ld      a, (NIC_PTRLO)
        and     0xFF
        ld      l, a
        ld      a, (NIC_PTRH)
        and     0x07
        or      l
        jr      z, uh_no_hi
        inc     h
uh_no_hi:
        ld      b, 0x60
        or      b
        ld      h, a
        ld      de, NIC_HDRBUF
        ld      b, 8
uh_read_loop:
        ld      a, h
        out     (NIC_IDM_ARH), a
        ld      a, l
        out     (NIC_IDM_ARL), a
        in      a, (NIC_IDM_DR)
        ld      (de), a
        inc     de
        djnz    uh_read_loop
        ld      a, (NIC_PTRLO)
        add     a, 8
        ld      (NIC_PTRLO), a
        jr      nc, uh_no_carry
        ld      a, (NIC_PTRH)
        inc     a
        ld      (NIC_PTRH), a
uh_no_carry:
        ld      hl, S0_RXRD0
        call    nic_set_ar
        ld      a, (NIC_PTRH)
        out     (NIC_IDM_DR), a
        ld      hl, S0_RXRD1
        call    nic_set_ar
        ld      a, (NIC_PTRLO)
        out     (NIC_IDM_DR), a
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_RECV
        out     (NIC_IDM_DR), a
        call    cr_wait
        ld      hl, NIC_HDRBUF
        ld      de, NIC_PEERIP
        ld      b, 4
uh_copy_ip:
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        djnz    uh_copy_ip
        ld      a, (hl)
        ld      (NIC_PEERPORT), a
        inc     hl
        ld      a, (hl)
        ld      (NIC_PEERPORT1), a
        inc     hl
        ld      a, (hl)
        ld      (NIC_PLENH), a
        inc     hl
        ld      a, (hl)
        ld      (NIC_PLENL), a
        ret

; --- RX read (payload) -----------------------------------------------------
; NIC_RXLEN = payload length. Reads from the socket RX buffer into NIC_RDBUF,
; then RX_RD += len and issue RECV.
rx_read:
        ld      hl, S0_RXRD0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRH), a
        ld      hl, S0_RXRD1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRLO), a
        ld      a, (NIC_PTRLO)
        and     0xFF
        ld      l, a
        ld      a, (NIC_PTRH)
        and     0x07
        or      l
        jr      z, rx_no_hi
        inc     h
rx_no_hi:
        ld      b, 0x60
        or      b
        ld      h, a
        ld      hl, NIC_RDBUF
        ld      a, (NIC_RXLEN)
        ld      b, a
rx_read_loop:
        ld      a, h
        out     (NIC_IDM_ARH), a
        ld      a, l
        out     (NIC_IDM_ARL), a
        in      a, (NIC_IDM_DR)
        ld      (hl), a
        inc     hl
        djnz    rx_read_loop
        ld      a, (NIC_PTRLO)
        ld      hl, (NIC_RXLEN)
        ld      b, l
        add     a, b
        ld      (NIC_PTRLO), a
        jr      nc, rx_no_carry
        ld      a, (NIC_PTRH)
        inc     a
        ld      (NIC_PTRH), a
rx_no_carry:
        ld      hl, S0_RXRD0
        call    nic_set_ar
        ld      a, (NIC_PTRH)
        out     (NIC_IDM_DR), a
        ld      hl, S0_RXRD1
        call    nic_set_ar
        ld      a, (NIC_PTRLO)
        out     (NIC_IDM_DR), a
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_RECV
        out     (NIC_IDM_DR), a
        call    cr_wait
        ret

; --- UDP send (echo to peer) -----------------------------------------------
; Sets Sn_DIPR/Sn_DPORT from the peer, writes NIC_RXLEN bytes from NIC_RDBUF
; to the TX buffer, TX_WR += len, and issues SEND.
udp_send:
        ld      hl, S0_DIPR0
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0400
        ld      hl, NIC_PEERIP
        otir
        ld      hl, S0_DPORT0
        call    nic_set_ar
        ld      a, (NIC_PEERPORT)
        out     (NIC_IDM_DR), a
        ld      hl, S0_DPORT1
        call    nic_set_ar
        ld      a, (NIC_PEERPORT1)
        out     (NIC_IDM_DR), a
        ld      hl, S0_TXWR0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRH), a
        ld      hl, S0_TXWR1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRLO), a
        ld      a, (NIC_PTRLO)
        and     0xFF
        ld      l, a
        ld      a, (NIC_PTRH)
        and     0x07
        or      l
        jr      z, tx_no_hi
        inc     h
tx_no_hi:
        ld      b, 0x40
        or      b
        ld      h, a
        ld      hl, NIC_RDBUF
        ld      a, (NIC_RXLEN)
        ld      b, a
tx_write_loop:
        ld      a, h
        out     (NIC_IDM_ARH), a
        ld      a, l
        out     (NIC_IDM_ARL), a
        ld      a, (hl)
        out     (NIC_IDM_DR), a
        inc     hl
        djnz    tx_write_loop
        ld      a, (NIC_PTRLO)
        ld      hl, (NIC_RXLEN)
        ld      b, l
        add     a, b
        ld      (NIC_PTRLO), a
        jr      nc, tx_no_carry
        ld      a, (NIC_PTRH)
        inc     a
        ld      (NIC_PTRH), a
tx_no_carry:
        ld      hl, S0_TXWR0
        call    nic_set_ar
        ld      a, (NIC_PTRH)
        out     (NIC_IDM_DR), a
        ld      hl, S0_TXWR1
        call    nic_set_ar
        ld      a, (NIC_PTRLO)
        out     (NIC_IDM_DR), a
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_SEND
        out     (NIC_IDM_DR), a
        call    cr_wait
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

; A = one decimal byte (0-255) appended to the line.
line_dec:
        ld      h, 0
        ld      l, a
        ld      bc, 100
        call    line_dec_pair
        ld      bc, 10
        call    line_dec_pair
        ld      a, l
        add     a, '0'
        jp      line_ch
line_dec_pair:
        ld      a, '0'
line_dec_div:
        or      a
        sbc     hl, bc
        jr      c, line_dec_done
        inc     a
        jr      line_dec_div
line_dec_done:
        add     hl, bc
        push    hl
        call    line_ch
        pop     hl
        ret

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
NIC_SR:         defb    0
NIC_RSRH:       defb    0
NIC_RSRLO:      defb    0
NIC_RXLEN:      defb    0
NIC_PTRH:       defb    0
NIC_PTRLO:      defb    0
NIC_ECHOED:     defb    0
NIC_PLENH:      defb    0
NIC_PLENL:      defb    0
NIC_PEERPORT:   defb    0
NIC_PEERPORT1:  defb    0
NIC_PEERIP:     defs    4
NIC_HDRBUF:     defs    8
NIC_RDBUF:      defs    256
NIC_LINE:       defs    64

; Network info byte arrays (for net_set_info).
nic_mac:        defb    NET_MAC0, NET_MAC1, NET_MAC2, NET_MAC3, NET_MAC4, NET_MAC5
nic_ip:         defb    NET_IP0, NET_IP1, NET_IP2, NET_IP3
nic_sub:        defb    NET_SUB0, NET_SUB1, NET_SUB2, NET_SUB3
nic_gw:         defb    NET_GW0, NET_GW1, NET_GW2, NET_GW3

msg_banner:     defm    "NIC UDP v1  (SLOT1 socket0 echo server)"
                defb    0
msg_verr:       defm    "VERR: 0x"
                defb    0
msg_ip:         defm    "IP: "
                defb    0
msg_dot:        defm    "."
                defb    0
msg_link:       defm    "LINK: "
                defb    0
msg_linkup:     defm    "UP"
                defb    0
msg_nolink:     defm    "DOWN (no cable?)"
                defb    0
msg_listen:     defm    "UDP ECHO on port 2324"
                defb    0
msg_closed:     defm    "SOCKET CLOSED"
                defb    0
msg_ok:         defm    "OK"
                defb    0
msg_bad51:      defm    "  BAD (want 0x51)"
                defb    0
msg_result:     defm    "RESULT: "
                defb    0
msg_run:        defm    "RUN (echoed 0 datagrams)"
                defb    0
msg_pass:       defm    "PASS (echoed data)"
                defb    0
msg_press:      defm    "Press any key to return to the Shell."
                defb    0

        include "gamelib.asm"




