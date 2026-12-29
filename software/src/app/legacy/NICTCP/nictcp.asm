; NICTCP — W5100S TCP server loopback (SLOT1, ports 50h-53h, socket 0).
;
; nicdiag/NICREG/NICPHY prove the chip, the register map, and the PHY. NICTCP
; exercises the full data path: socket open, TX/RX buffer pointer math, the
; SEND/RECV commands, and the on-chip TCP engine. It runs a TCP server on
; socket 0 that echoes every received byte back to the peer (the classic
; WIZnet loopback).
;
;   1. Soft reset, set the network info (SHAR/SIPR/SUBR/GAR), wait for link.
;   2. Open socket 0 as TCP on the listen port, LISTEN.
;   3. Loop: on a connection, read RX data from the socket RX buffer into a
;      local buffer, write it back to the TX buffer, and SEND. On peer close,
;      DISCON and reopen.
;
; The app reports link + socket state on the console and echoes over the
; wire. To test: connect with `telnet <Z80-IP> <port>` (or any TCP client)
; and type; every character is echoed back. RESULT stays "RUN" while serving
; and flips to PASS once at least one byte has been echoed (proving the whole
; path works). Press a key to stop and return to the Shell.
;
; Network config is static (no DHCP on the Z80). Edit the constants below to
; match your LAN. The default is 192.168.1.200/24, gw 192.168.1.1, port 2323.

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
LISTEN_PORT:    equ     2323
LISTEN_PORT_LO: equ     (LISTEN_PORT & 0xFF)
LISTEN_PORT_HI: equ     (LISTEN_PORT / 256)
; --- TCP client mode (Z80 dials out to the PC; avoids Windows inbound/routing) ---
; 1 = client (Z80 connects to the PC), 0 = server (PC connects to the Z80).
TCP_MODE_CLIENT: equ    1
; Peer port to dial.
PEER_PORT:      equ     2323
PEER_PORT_LO:   equ     (PEER_PORT & 0xFF)
PEER_PORT_HI:   equ     (PEER_PORT / 256)
; Client connect timeout (ticks) and max retry attempts per IP.
CONN_TIMEOUT:   equ     1500
CONN_RETRIES:   equ     2
; Delay between retry attempts (ticks, ~0.5 s each).
RETRY_DELAY:    equ     500
; Number of candidate peer IPs to sweep (see peer_ips[] in the data section).
PEER_IP_COUNT:  equ     4
; Socket 0 buffer sizes: 2 KB TX, 2 KB RX (the W5100S default).
TXMEM_SIZE:     equ     0x02
RXMEM_SIZE:     equ     0x02

; Socket-0 register offsets (block 0x0400).
S0_MR:          equ     0x0400
S0_CR:          equ     0x0401
S0_IR:          equ     0x0402
S0_SR:          equ     0x0403
S0_PORT0:       equ     0x0404
S0_PORT1:       equ     0x0405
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
S0_DIPR0:       equ     0x040C
S0_DIPR1:       equ     0x040D
S0_DIPR2:       equ     0x040E
S0_DIPR3:       equ     0x040F
S0_DPORT0:      equ     0x0410
S0_DPORT1:      equ     0x0411
S0_RTR:         equ     0x0432
S0_RCR:         equ     0x0434

; Socket protocol / command / interrupt / status constants.
SN_MR_TCP:      equ     0x01
SN_CR_OPEN:     equ     0x01
SN_CR_LISTEN:   equ     0x02
SN_CR_CONNECT:  equ     0x04
SN_CR_DISCON:   equ     0x08
SN_CR_CLOSE:    equ     0x10
SN_CR_SEND:     equ     0x20
SN_CR_RECV:     equ     0x40
SN_IR_CON:      equ     0x01
SN_IR_DISCON:   equ     0x02
SN_IR_RECV:     equ     0x04
SN_IR_TIMEOUT:  equ     0x08
SN_IR_SENDOK:   equ     0x10
SOCK_CLOSED:    equ     0x00
SOCK_INIT:      equ     0x13
SOCK_LISTEN:    equ     0x14
SOCK_ESTABLISHED: equ   0x17
SOCK_CLOSE_WAIT: equ    0x1C

; TX/RX buffer base addresses (socket 0 is the first block).
TXBUF_BASE:     equ     0x4000
RXBUF_BASE:     equ     0x6000

; Common register offsets not in hw.inc (NIC_REG_MR/SHAR/PHYSR/VERR/TCNTR are).
NIC_REG_GAR:    equ     0x0001
NIC_REG_SUBR:   equ     0x0005
NIC_REG_SIPR:   equ     0x000F

app_nictcp:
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

        ; Branch: client mode dials out to the PC, server mode listens.
        ld      a, TCP_MODE_CLIENT
        or      a
        jp      nz, nic_client_init

        ; --- server mode: open socket 0 as TCP on the listen port -----------
        ld      hl, S0_MR
        call    nic_set_ar
        ld      a, SN_MR_TCP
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

        ; LISTEN.
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_LISTEN
        out     (NIC_IDM_DR), a
        call    cr_wait
        call    line_reset
        ld      hl, msg_listen
        call    line_str
        call    line_flush
        ld      a, '5'
        call    g_dbg

        jp      nic_loop

        ; --- TCP client mode: sweep peer IPs with retries -------------------
; Snapshot socket registers and print them. Tells us whether the SYN is
; leaving the chip: TXWR>0 means the TCP engine built a SYN segment;
; TXFSR dropping means it was transmitted.
nic_diag_dump:
        ; Sn_SR
        ld      hl, S0_SR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_SR), a
        ; Sn_IR
        ld      hl, S0_IR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_IR), a
        ; Sn_MR
        ld      hl, S0_MR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_MR), a
        ; Sn_TXWR (16-bit, hi then lo)
        ld      hl, S0_TXWR0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_TXWRH), a
        ld      hl, S0_TXWR1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_TXWRL), a
        ; Sn_TXFSR (16-bit, hi then lo)
        ld      hl, S0_TXFSR0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_TXFSRH), a
        ld      hl, S0_TXFSR1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_TXFSRL), a
        ; Sn_DIPR (4 bytes) + Sn_DPORT (2 bytes) readback
        ld      hl, S0_DIPR0
        call    nic_set_ar
        ld      b, 4
nic_dipr_rb:
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_DIPR), a
        inc     hl
        ld      (hl), 0
        djnz    nic_dipr_rb
        ld      hl, S0_DPORT0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_D_DPORT), a
        in      a, (NIC_IDM_DR)
        ld      hl, NIC_D_DPORT
        inc     hl
        ld      (hl), a
        ; Print: DIAG SR=xx IR=xx MR=xx TXWR=xxxx TXFSR=xxxx DIPR=xxxxxxxx DPORT=xxxx
        call    line_reset
        ld      hl, msg_dstart
        call    line_str
        ld      a, (NIC_D_SR)
        call    line_hex
        ld      hl, msg_d_ir
        call    line_str
        ld      a, (NIC_D_IR)
        call    line_hex
        ld      hl, msg_d_mr
        call    line_str
        ld      a, (NIC_D_MR)
        call    line_hex
        ld      hl, msg_d_txwr
        call    line_str
        ld      a, (NIC_D_TXWRH)
        call    line_hex
        ld      a, (NIC_D_TXWRL)
        call    line_hex
        ld      hl, msg_d_txfsr
        call    line_str
        ld      a, (NIC_D_TXFSRH)
        call    line_hex
        ld      a, (NIC_D_TXFSRL)
        call    line_hex
        ld      hl, msg_d_dipr
        call    line_str
        ld      hl, NIC_D_DIPR
        ld      b, 4
nic_dipr_print:
        ld      a, (hl)
        call    line_hex
        inc     hl
        djnz    nic_dipr_print
        ld      hl, msg_d_dport
        call    line_str
        ld      hl, NIC_D_DPORT
        ld      b, 2
nic_dport_print:
        ld      a, (hl)
        call    line_hex
        inc     hl
        djnz    nic_dport_print
        call    line_flush
        ret

; One-time readback of the network config to verify SIPR/SHAR really took.
nic_net_readback:
        ld      a, (NIC_D_DONE)
        or      a
        ret     nz
        ld      a, 1
        ld      (NIC_D_DONE), a
        call    line_reset
        ld      hl, msg_netcfg
        call    line_str
        ; SIPR (4 bytes at 0x000F)
        ld      hl, NIC_REG_SIPR
        call    nic_set_ar
        ld      b, 4
nic_sipr_loop:
        in      a, (NIC_IDM_DR)
        call    line_hex
        djnz    nic_sipr_loop
        ld      hl, msg_net_shar
        call    line_str
        ; SHAR (6 bytes at 0x0009)
        ld      hl, NIC_REG_SHAR
        call    nic_set_ar
        ld      b, 6
nic_shar_loop:
        in      a, (NIC_IDM_DR)
        call    line_hex
        djnz    nic_shar_loop
        call    line_flush
        ret

nic_client_init:
        ld      a, 0
        ld      (NIC_PEERIDX), a
        ; Verify the network config actually took (SIPR/SHAR readback).
        call    nic_net_readback
        ; Set retransmit timeout (Sn_RTR, 2-byte) and retry count (Sn_RCR).
        ; RTR=0x0001 => 200 ms, RCR=8 retries.
        ld      hl, S0_RTR
        call    nic_set_ar
        ld      a, 0x00
        out     (NIC_IDM_DR), a
        ld      a, 0x01
        out     (NIC_IDM_DR), a
        ld      hl, S0_RCR
        call    nic_set_ar
        ld      a, 8
        out     (NIC_IDM_DR), a
nic_client_next_ip:
        ; Check if we've exhausted all peer IPs.
        ld      a, (NIC_PEERIDX)
        cp      PEER_IP_COUNT
        jp      nc, nic_client_allfail
        ; Load the current peer IP into the socket.
        ld      a, (NIC_PEERIDX)
        ld      b, a
        add     a, a
        add     a, a
        ld      c, a
        ld      b, 0
        ld      hl, peer_ips
        add     hl, bc
        ; Print which IP we're dialing (save HL; line_dec clobbers HL).
        push    hl
        call    line_reset
        ld      hl, msg_dialing
        call    line_str
        pop     hl
        push    hl
        ld      a, (hl)
        call    line_dec
        pop     hl
        inc     hl
        push    hl
        ld      a, (hl)
        call    line_dec
        pop     hl
        inc     hl
        push    hl
        ld      a, (hl)
        call    line_dec
        pop     hl
        inc     hl
        push    hl
        ld      a, (hl)
        call    line_dec
        pop     hl
        call    line_flush
        ; Open socket 0 as TCP (local port 0 = auto).
        ld      hl, S0_MR
        call    nic_set_ar
        ld      a, SN_MR_TCP
        out     (NIC_IDM_DR), a
        ld      hl, S0_PORT0
        call    nic_set_ar
        ld      a, 0
        out     (NIC_IDM_DR), a
        ld      hl, S0_PORT1
        call    nic_set_ar
        ld      a, 0
        out     (NIC_IDM_DR), a
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_OPEN
        out     (NIC_IDM_DR), a
        call    cr_wait
        ; Set the peer (destination) IP + port.
        ld      hl, S0_DIPR0
        call    nic_set_ar
        ld      a, (hl)
        out     (NIC_IDM_DR), a
        ld      hl, S0_DIPR1
        call    nic_set_ar
        ld      a, (hl)
        out     (NIC_IDM_DR), a
        ld      hl, S0_DIPR2
        call    nic_set_ar
        ld      a, (hl)
        out     (NIC_IDM_DR), a
        ld      hl, S0_DIPR3
        call    nic_set_ar
        ld      a, (hl)
        out     (NIC_IDM_DR), a
        ld      hl, S0_DPORT0
        call    nic_set_ar
        ld      a, PEER_PORT_LO
        out     (NIC_IDM_DR), a
        ld      hl, S0_DPORT1
        call    nic_set_ar
        ld      a, PEER_PORT_HI
        out     (NIC_IDM_DR), a
        ; CONNECT.
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_CONNECT
        out     (NIC_IDM_DR), a
        call    cr_wait
        ; Snapshot the socket registers to see if the SYN is leaving the chip.
        call    nic_diag_dump
        call    line_reset
        ld      hl, msg_connecting
        call    line_str
        call    line_flush
        ; Wait for ESTABLISHED (up to CONN_TIMEOUT ticks) or CLOSED (failed).
        ld      de, NIC_T0
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      (NIC_T0), de
nic_client_wait:
        ld      hl, S0_SR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_SR), a
        ld      a, (NIC_SR)
        cp      SOCK_ESTABLISHED
        jp      z, nic_client_ok
        cp      SOCK_CLOSED
        jp      z, nic_client_retry
        ; Check for TIMEOUT interrupt.
        ld      hl, S0_IR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        and     SN_IR_TIMEOUT
        jr      z, nic_client_no_timeout
        ld      hl, S0_IR
        call    nic_set_ar
        ld      a, SN_IR_TIMEOUT
        out     (NIC_IDM_DR), a
        jp      nic_client_retry
nic_client_no_timeout:
        ; ~CONN_TIMEOUT ticks elapsed.
        ld      de, NIC_T1
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      (NIC_T1), de
        ld      hl, NIC_T1
        ld      bc, CONN_TIMEOUT
        sbc     hl, bc
        ld      (NIC_T1), hl
        ld      hl, NIC_T0
        ld      (NIC_T0), hl
        ld      hl, NIC_T1
        or      h
        jr      nz, nic_client_wait
        jp      nic_client_retry
nic_client_retry:
        ; Decrement the retry counter; if exhausted, try the next IP.
        ld      a, (NIC_RETRY)
        or      a
        jp      nz, nic_client_do_retry
        ; Retries exhausted for this IP; move to the next one.
        ld      a, CONN_RETRIES
        ld      (NIC_RETRY), a
        ld      a, (NIC_PEERIDX)
        inc     a
        ld      (NIC_PEERIDX), a
        jp      nic_client_next_ip
nic_client_do_retry:
        dec     a
        ld      (NIC_RETRY), a
        ; Show which retry we're on + the socket status.
        call    line_reset
        ld      hl, msg_retry
        call    line_str
        ld      a, (NIC_RETRY)
        call    line_dec
        ld      hl, msg_sr
        call    line_str
        ld      a, (NIC_SR)
        call    line_hex
        call    line_flush
        ; Close the socket and wait for CLOSED (with timeout).
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_CLOSE
        out     (NIC_IDM_DR), a
        call    cr_wait
        ; Wait for the socket to actually reach CLOSED.
        ld      c, 50
nic_wait_closed:
        ld      hl, S0_SR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        cp      SOCK_CLOSED
        jr      z, nic_retry_setup
        ld      a, 1
        call    g_wait
        dec     c
        jr      nz, nic_wait_closed
        ; If the socket is stuck, do a soft reset to recover.
        ld      a, NIC_MR_SWR | NIC_MR_RESET
        out     (NIC_MR), a
        ld      a, 15
        call    g_wait
nic_retry_setup:
        ; Delay RETRY_DELAY ticks.
        ld      de, NIC_T0
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      (NIC_T0), de
nic_retry_delay:
        ld      de, NIC_T1
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      (NIC_T1), de
        ld      hl, NIC_T1
        ld      bc, RETRY_DELAY
        sbc     hl, bc
        ld      (NIC_T1), hl
        ld      hl, NIC_T0
        ld      (NIC_T0), hl
        ld      hl, NIC_T1
        or      h
        jr      nz, nic_retry_delay
        jp      nic_client_next_ip
nic_client_ok:
        call    line_reset
        ld      hl, msg_connected
        call    line_str
        call    line_flush
        ld      a, '5'
        call    g_dbg
        jp      nic_loop
nic_client_allfail:
        call    line_reset
        ld      hl, msg_allfail
        call    line_str
        call    line_flush
        jp      nic_result

        ; --- Main serve loop ----------------------------------------------
nic_loop:
        ; Check for a key to exit.
        ld      a, SYS_CONSOLE_POLL
        rst     0x08
        or      a
        jp      nz, nic_exit

        ; Read the socket status + interrupt.
        ld      hl, S0_SR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_SR), a
        ld      hl, S0_IR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_IR), a

        ; Show the live status a few times so we can see what the socket is
        ; actually doing (00=closed, 13=init, 14=listen, 17=established).
        ld      a, (NIC_DIAGCNT)
        or      a
        jr      nz, nic_loop_state
        call    nic_diag_show
nic_loop_state:
        ld      a, (NIC_DIAGCNT)
        inc     a
        ld      (NIC_DIAGCNT), a

        ; ESTABLISHED: echo any received data.
        ld      a, (NIC_SR)
        cp      SOCK_ESTABLISHED
        jp      nz, nic_loop_listen

        ; Clear the CON interrupt once.
        ld      a, (NIC_IR)
        and     SN_IR_CON
        jr      z, nic_loop_data
        ld      hl, S0_IR
        call    nic_set_ar
        ld      a, SN_IR_CON
        out     (NIC_IDM_DR), a
        call    line_reset
        ld      hl, msg_conn
        call    line_str
        call    line_flush
nic_loop_data:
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
        ; Cap the echo at 255 bytes (local buffer size).
        ld      a, (NIC_RSRLO)
        cp      0xFF
        jr      c, nic_rx_len_ok
        ld      a, 0xFF
nic_rx_len_ok:
        ld      (NIC_RXLEN), a
        ; Read the data from the socket RX buffer into the local buffer.
        call    rx_read
        ; Echo it back through the TX buffer.
        call    tx_write
        ; Mark that we echoed at least one byte.
        ld      a, 1
        ld      (NIC_ECHOED), a
        jp      nic_loop

        ; Not established: handle CLOSE_WAIT (peer closed) or poll.
nic_loop_listen:
        ld      a, (NIC_SR)
        cp      SOCK_CLOSE_WAIT
        jp      nz, nic_loop_poll
        ; Peer closed: DISCON, then reopen.
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_DISCON
        out     (NIC_IDM_DR), a
        call    cr_wait
        call    line_reset
        ld      hl, msg_discon
        call    line_str
        call    line_flush
        ; Wait for CLOSED, then reopen + listen.
nic_reopen_wait:
        ld      hl, S0_SR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        cp      SOCK_CLOSED
        jr      z, nic_reopen
        ld      a, 1
        call    g_wait
        jp      nic_reopen_wait
nic_reopen:
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_OPEN
        out     (NIC_IDM_DR), a
        call    cr_wait
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_LISTEN
        out     (NIC_IDM_DR), a
        call    cr_wait
        jp      nic_loop

nic_loop_poll:
        ; No data right now; yield a little and poll again.
        ld      a, 1
        call    g_wait
        jp      nic_loop

; --- live status diagnostic ------------------------------------------------
; Prints "SR=NN IR=NN" (socket status + interrupt) on the next row.
nic_diag_show:
        call    line_reset
        ld      hl, msg_diag
        call    line_str
        ld      a, (NIC_SR)
        call    line_hex
        ld      hl, msg_ir
        call    line_str
        ld      a, (NIC_IR)
        call    line_hex
        call    line_flush
        ret


nic_exit:
        ; Close the socket before returning.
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
        jr      nz, nic_pass
        ld      hl, msg_run
        jr      nic_result_show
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
; Writes SHAR (6), SIPR (4), SUBR (4), GAR (4) via the auto-increment window.
net_set_info:
        ; SHAR
        ld      hl, NIC_REG_SHAR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0600
        ld      hl, nic_mac
        otir
        ; SIPR
        ld      hl, NIC_REG_SIPR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0400
        ld      hl, nic_ip
        otir
        ; SUBR
        ld      hl, NIC_REG_SUBR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0400
        ld      hl, nic_sub
        otir
        ; GAR
        ld      hl, NIC_REG_GAR
        call    nic_set_ar
        ld      bc, NIC_IDM_DR + 0x0400
        ld      hl, nic_gw
        otir
        ret

; --- Sn_CR wait ------------------------------------------------------------
; Wait until Sn_CR reads back 0 (the command was accepted).
cr_wait:
        ld      c, 200
cr_wait1:
        ld      hl, S0_CR
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        or      a
        ret     z
        ld      a, 1
        call    g_wait
        dec     c
        jr      nz, cr_wait1
        ret

; --- RX read ---------------------------------------------------------------
; NIC_RXLEN = number of bytes to read (capped at 255). Reads from the socket
; RX buffer into NIC_RDBUF. Mirrors wiz_recv_data: src = (RX_RD & mask) +
; RXBUF_BASE, read len bytes through the AI window, then RX_RD += len and
; issue RECV. The 2 KB buffer never wraps for a single <=255-byte read.
rx_read:
        ; ptr = RX_RD (16-bit).
        ld      hl, S0_RXRD0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRH), a
        ld      hl, S0_RXRD1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRLO), a
        ; src = (ptr & 0x07FF) + 0x6000.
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
        ; Read len bytes through the AI window into NIC_RDBUF.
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
        ; RX_RD += len.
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
        ; Issue RECV.
        ld      hl, S0_CR
        call    nic_set_ar
        ld      a, SN_CR_RECV
        out     (NIC_IDM_DR), a
        call    cr_wait
        ret

; --- TX write --------------------------------------------------------------
; NIC_RXLEN = number of bytes in NIC_RDBUF to send. Mirrors wiz_send_data:
; dst = (TX_WR & mask) + TXBUF_BASE, write len bytes through the AI window,
; then TX_WR += len and issue SEND.
tx_write:
        ld      hl, S0_TXWR0
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRH), a
        ld      hl, S0_TXWR1
        call    nic_set_ar
        in      a, (NIC_IDM_DR)
        ld      (NIC_PTRLO), a
        ; dst = (ptr & 0x07FF) + 0x4000.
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
        ; Write len bytes from NIC_RDBUF through the AI window.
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
        ; TX_WR += len.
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
        ; Issue SEND.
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
        ; Scroll: if we've run off the bottom, clear and restart at row 3.
        cp      24
        jr      c, no_scroll
        ld      a, SYS_CONSOLE_CLEAR
        rst     0x08
        ld      a, 3
no_scroll:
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
NIC_IR:         defb    0
NIC_DIAGCNT:    defb    0
NIC_T0:         defw    0
NIC_T1:         defw    0
NIC_RETRY:      defb    0
NIC_PEERIDX:    defb    0
; Diagnostic register snapshot (read right after CONNECT).
NIC_D_SR:       defb    0
NIC_D_IR:       defb    0
NIC_D_MR:       defb    0
NIC_D_TXWRH:    defb    0
NIC_D_TXWRL:    defb    0
NIC_D_TXFSRH:   defb    0
NIC_D_TXFSRL:   defb    0
NIC_D_DONE:     defb    0
NIC_D_DIPR:     defb    0, 0, 0, 0
NIC_D_DPORT:    defb    0, 0
; Candidate peer IPs to sweep (4 bytes each, little-endian). Edit to match
; your LAN. 127.0.0.1 first (guarantees the SYN goes out the Ethernet port).
peer_ips:       defb    127, 0, 0, 1        ; 127.0.0.1 (localhost)
                defb    192, 168, 1, 50     ; 192.168.1.50 (PC Ethernet)
                defb    192, 168, 1, 1      ; 192.168.1.1  (gateway)
                defb    172, 21, 0, 1       ; 172.21.0.1   (WLAN gateway)
NIC_RDBUF:      defs    256
NIC_LINE:       defs    64

; Network info byte arrays (for net_set_info).
nic_mac:        defb    NET_MAC0, NET_MAC1, NET_MAC2, NET_MAC3, NET_MAC4, NET_MAC5
nic_ip:         defb    NET_IP0, NET_IP1, NET_IP2, NET_IP3
nic_sub:        defb    NET_SUB0, NET_SUB1, NET_SUB2, NET_SUB3
nic_gw:         defb    NET_GW0, NET_GW1, NET_GW2, NET_GW3

msg_banner:     defm    "NIC TCP v1  (SLOT1 socket0 server loopback)"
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
msg_listen:     defm    "LISTENING on port 2323 (echo)"
                defb    0
msg_client:     defm    "CLIENT: sweeping peer IPs"
                defb    0
msg_dialing:    defm    "dialing "
                defb    0
msg_connecting: defm    "CONNECTING..."
                defb    0
msg_retry:      defm    "retry "
                defb    0
msg_sr:         defm    " SR="
                defb    0
msg_dstart:     defm    "DIAG SR="
                defb    0
msg_d_ir:       defm    " IR="
                defb    0
msg_d_mr:       defm    " MR="
                defb    0
msg_d_txwr:     defm    " TXWR="
                defb    0
msg_d_txfsr:    defm    " TXFSR="
                defb    0
msg_netcfg:     defm    "NET SIPR="
                defb    0
msg_net_shar:   defm    " SHAR="
                defb    0
msg_d_dipr:     defm    " DIPR="
                defb    0
msg_d_dport:    defm    " DPORT="
                defb    0
msg_connected:  defm    "CONNECTED (echo)"
                defb    0
msg_connfail:   defm    "CONNECT FAILED (SR="
                defb    0
msg_allfail:    defm    "ALL PEER IPs FAILED"
                defb    0
msg_diag:       defm    "SR="
                defb    0
msg_ir:         defm    " IR="
                defb    0
msg_conn:       defm    "CONNECTED"
                defb    0
msg_discon:     defm    "DISCONNECTED"
                defb    0
msg_closed:     defm    "SOCKET CLOSED"
                defb    0
msg_ok:         defm    "OK"
                defb    0
msg_bad51:      defm    "  BAD (want 0x51)"
                defb    0
msg_result:     defm    "RESULT: "
                defb    0
msg_run:        defm    "RUN (echoed 0 bytes)"
                defb    0
msg_pass:       defm    "PASS (echoed data)"
                defb    0
msg_press:      defm    "Press any key to return to the Shell."
                defb    0

        include "gamelib.asm"




