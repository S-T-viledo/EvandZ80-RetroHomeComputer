; PS/2 remote mode, 7.3728 MHz. Include after HW.INC. Foreground only.
; Clobbers AF/BC/DE/HL. Carry = error, A = diagnostic code.
; Enter with interrupts enabled. Hold keyboard CLK low during transfers.
; Reserve CH2 for keyboard sampling only. Leave gaps between polls for keyboard traffic.
ms_unlock:
        push af
        ld a,0xff
        out (PIO_A_DATA),a
        ld a,CTC_CH2_PS2_CTRL
        out (CTC_CH2),a
        ld a,1
        out (CTC_CH2),a
        pop af
        ei
        ret
mouse_open:
        call ms_initialize
        jp ms_unlock
ms_initialize:
        ld a,0xff
        out (PIO_A_DATA),a
        ld a,0xcf
        out (PIO_A_CTRL),a
        ld a,0x33
        out (PIO_A_CTRL),a
        ld a,7
        out (PIO_A_CTRL),a
        ld a,0xff
        out (PIO_A_DATA),a
        call ms_command         ; reset
        ret c
        call ms_unlock
        ld de,24                ; BAT can take several hundred ms
        call ms_receive
        ret c
        cp 0xaa
        jr nz,ms_bad_reply
        call ms_read
        ret c
        or a
        jr nz,ms_bad_reply
        call ms_unlock          ; release keyboard after BAT and ID
        ld a,0xf0               ; remote
        jp ms_command
ms_bad_reply:
        ld a,8
        scf
        ret

mouse_close:
        ld a,0xff
        out (PIO_A_DATA),a
        ld a,0xcf
        out (PIO_A_CTRL),a
        ld a,0xf3
        out (PIO_A_CTRL),a
        ld a,7
        out (PIO_A_CTRL),a
        ld a,0xff
        out (PIO_A_DATA),a
        ret

; Success: HL = signed DX, DE = signed DY (up positive), A = MRL.
; Raw flags include Y/X overflow in bits 7/6. Ignore overflowing axes.
mouse_poll:
        call ms_packet
        jp ms_unlock
ms_packet:
        ld a,0xeb
        call ms_command
        ret c
        call ms_read
        ret c
        ld (mouse_flags),a
        call ms_read
        ret c
        ld (mouse_x),a
        call ms_read
        ret c
        ld (mouse_y),a
        ld e,a
        ld a,(mouse_x)
        ld l,a
        ld h,0
        ld d,h
        ld a,(mouse_flags)
        bit 3,a
        jr z,ms_bad_reply
        bit 4,a
        jr z,ms_positive_x
        dec h
ms_positive_x:
        bit 5,a
        jr z,ms_positive_y
        dec d
ms_positive_y:
        and 7
        ret

ms_command:
        ld (mouse_cmd),a
        ld c,a
        ; Require a continuous idle interval longer than a keyboard bit.
        ; Stop CH2 before driving PA3 low, or we inject a false falling edge.
        ld hl,1800
ms_idle_reset:
        ld b,32
ms_idle_wait:
        dec hl
        ld a,h
        or l
        jr nz,ms_check_bus
        ld a,7
        scf
        ret
ms_check_bus:
        in a,(PIO_A_DATA)
        and 3
        cp 3
        jr nz,ms_idle_reset
        djnz ms_idle_wait
        di
        ld a,CTC_CHANNEL_RESET
        out (CTC_CH2),a
        ld a,0x77
        out (PIO_A_DATA),a
        ld b,128
ms_hold:
        djnz ms_hold
        ld a,0x37
        out (PIO_A_DATA),a
        nop
        nop
        ld a,0xb7
        out (PIO_A_DATA),a
        ld b,9
        ld d,1
        ld hl,2300
        call ms_low_loop
        jr c,ms_no_clock
ms_send:
        srl c
        ld a,0xb7
        jr nc,ms_drive
        ld a,d
        xor 1
        ld d,a
        ld a,0xf7
ms_drive:
        out (PIO_A_DATA),a
        call ms_high
        jp c,ms_stall
        ld a,b
        cp 2
        jr nz,ms_next
        ld c,d
ms_next:
        call ms_low
        jp c,ms_stall
        djnz ms_send
        ld a,0xf7               ; stop
        out (PIO_A_DATA),a
        call ms_high
        jp c,ms_stall
        call ms_low
        jp c,ms_stall
        bit 4,a                 ; physical ACK
        jr nz,ms_no_ack
        call ms_high
        jp c,ms_stall
        call ms_read
        ret c
        cp 0xfa
        jp nz,ms_bad_reply
        ret
ms_no_clock:
        ld a,1
        jr ms_fail
ms_stall:
        ld a,2
        jr ms_fail
ms_no_ack:
        ld a,3
ms_fail:
        ld c,a
        ld a,0xf7
        out (PIO_A_DATA),a
        ld a,c
        scf
        ret

ms_low:
        ld hl,256
ms_low_loop:
        in a,(PIO_A_DATA)
        bit 5,a
        jr z,ms_edge
        dec hl
        ld a,h
        or l
        jr nz,ms_low_loop
        scf
        ret
ms_high:
        ld hl,256
ms_high_loop:
        in a,(PIO_A_DATA)
        bit 5,a
        jr nz,ms_edge
        dec hl
        ld a,h
        or l
        jr nz,ms_high_loop
        scf
        ret
ms_edge:
        or a
        ret

ms_read:
        ld hl,2300
        call ms_low_loop
        jr nc,ms_start
        jr ms_timeout
ms_receive:
        ld hl,12000
        call ms_low_loop
        jr nc,ms_start
        dec de
        ld a,d
        or e
        jr nz,ms_receive
ms_timeout:
        ld a,4
        scf
        ret
ms_start:
        di
        ld a,CTC_CHANNEL_RESET
        out (CTC_CH2),a
        in a,(PIO_A_DATA)
        bit 4,a
        ld a,0xf7
        out (PIO_A_DATA),a
        jr nz,ms_frame
        ld b,8
        ld c,0
ms_bit:
        call ms_high
        jp c,ms_stall
        call ms_low
        jp c,ms_stall
        and 0x10
        add a,0xf0
        rr c
        djnz ms_bit
        call ms_high
        jp c,ms_stall
        call ms_low
        jp c,ms_stall
        and 0x10
        xor c
        jp pe,ms_parity
        call ms_high
        jp c,ms_stall
        call ms_low
        jp c,ms_stall
        bit 4,a
        jr z,ms_frame
        call ms_high
        jp c,ms_stall
        ld a,c
        ld (mouse_last),a
        or a
        ret
ms_frame:
        ld a,5
        scf
        ret
ms_parity:
        ld a,6
        scf
        ret
mouse_cmd: db 0
mouse_last: db 0
mouse_flags: db 0
mouse_x: db 0
mouse_y: db 0
