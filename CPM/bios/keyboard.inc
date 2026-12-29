; PIO A / CTC2, Set 2. Keep both register banks available to .COM code.
key_ring equ 0FD00h
key_init:
	xor a
	ld (key_head),a
	ld (key_tail),a
	ld (key_flags),a
	ld (key_ready),a
	ld a,0FFh
	out (04h),a
	ld a,0CFh
	out (05h),a
	ld a,0F3h
	out (05h),a
	ld a,7
	out (05h),a
	ld a,0FFh
	out (04h),a
	ld a,3
	out (08h),a
	out (09h),a
	out (0Ah),a
	out (0Bh),a
	ld hl,key_irq
	ld (0FE44h),hl
	ld a,0FEh
	ld i,a
	im 2
	ld a,40h
	out (08h),a
	ld a,0D7h
	out (0Ah),a
	ld a,1
	out (0Ah),a
	ret

key_irq:
	push af
	in a,(04h)
	push hl
	ld hl,(key_head) ; only L matters
	ld h,0FDh
	ld (hl),a
	inc l
	ld a,(key_tail)
	cp l
	jr z,key_full
	ld a,l
	ld (key_head),a
key_full:
	pop hl
	pop af
	ei
	reti

dual_input:
	call dual_status
	or a
	jr z,dual_input
	ld a,(key_ready)
	or a
	jp z,conin
	xor a
	ld (key_ready),a
	ld a,(key_char)
	ret

dual_status:
	push bc
	push de
	push hl
	call key_poll
	pop hl
	pop de
	pop bc
	or a
	ret nz
	jp const

; Peek without consuming the translated byte on repeated CONST calls.
key_poll:
	ld a,(key_ready)
	or a
	ret nz
key_next:
	ld a,(key_tail)
	ld l,a
	ld h,0FDh
	ld a,(key_head)
	sub l
	cp 11
	jr nc,key_frame
	xor a
	ret
key_frame:
	inc l
	ld a,l
	ld (key_tail),a
	dec l
	bit 0,(hl)
	jr nz,key_next
	inc l
	ld b,8
key_bit:
	ld a,(hl)
	rra
	rr c
	inc l
	djnz key_bit
	ld a,(hl)
	and 1
	xor c
	jp pe,key_next ; odd parity including parity bit
	inc l
	bit 0,(hl)
	jr z,key_next
	inc l
	ld a,l
	ld (key_tail),a
	ld hl,key_flags ; bit 7 break, 6 extended, 3 caps, 2 ctrl, 1:0 shift
	ld a,c
	cp 0F0h
	jr nz,key_not_break
	set 7,(hl)
	jr key_next
key_not_break:
	cp 0E0h
	jr nz,key_scan
	set 6,(hl)
	jr key_next
key_scan:
	ld d,(hl)
	res 7,(hl)
	res 6,(hl)
	ld b,4
	cp 14h
	jr z,key_mod
	bit 6,d
	jr z,key_plain
	cp 5Ah
	jr nz,key_next
key_plain:
	ld b,1
	cp 12h
	jr z,key_mod
	ld b,2
	cp 59h
	jr z,key_mod
	bit 7,d
	jr nz,key_next
	cp 58h
	jr nz,key_lookup
	ld a,(hl)
	xor 8
	ld (hl),a
	jp key_next
key_mod:
	ld a,b
	or (hl)
	bit 7,d
	jr z,key_store
	ld a,b
	cpl
	and (hl)
key_store:
	ld (hl),a
	jp key_next

key_lookup:
	ld hl,key_table
key_search:
	ld a,(hl)
	or a
	jp z,key_next
	inc hl
	cp c
	jr z,key_found
	inc hl
	inc hl
	jr key_search
key_found:
	ld a,d
	and 3
	jr z,key_shift
	ld a,1
key_shift:
	ld b,a
	ld a,(hl)
	cp 'a'
	jr c,key_case
	cp 'z'+1
	jr nc,key_case
	bit 2,d
	jr z,key_caps
	and 1Fh
	jr key_save
key_caps:
	bit 3,d
	jr z,key_case
	ld a,b
	xor 1
	ld b,a
key_case:
	ld a,b
	or a
	jr z,key_normal
	inc hl
key_normal:
	ld a,(hl)
key_save:
	ld (key_char),a
	ld a,0FFh
	ld (key_ready),a
	ret
key_head: db 0
key_tail: db 0
key_flags: db 0
key_ready: db 0
key_char: db 0
; Scan / normal / shifted, from software/src/kernel/KEYBOARD.ASM.
key_table:
	db 01Ch, 'a', 'A', 032h, 'b', 'B', 021h, 'c', 'C'
	db 023h, 'd', 'D', 024h, 'e', 'E', 02Bh, 'f', 'F'
	db 034h, 'g', 'G', 033h, 'h', 'H', 043h, 'i', 'I'
	db 03Bh, 'j', 'J', 042h, 'k', 'K', 04Bh, 'l', 'L'
	db 03Ah, 'm', 'M', 031h, 'n', 'N', 044h, 'o', 'O'
	db 04Dh, 'p', 'P', 015h, 'q', 'Q', 02Dh, 'r', 'R'
	db 01Bh, 's', 'S', 02Ch, 't', 'T', 03Ch, 'u', 'U'
	db 02Ah, 'v', 'V', 01Dh, 'w', 'W', 022h, 'x', 'X'
	db 035h, 'y', 'Y', 01Ah, 'z', 'Z'
	db 016h, '1', '!', 01Eh, '2', '@', 026h, '3', '#'
	db 025h, '4', '$', 02Eh, '5', '%', 036h, '6', '^'
	db 03Dh, '7', '&', 03Eh, '8', '*', 046h, '9', '('
	db 045h, '0', ')'
	db 029h, ' ', ' ', 05Ah, 13, 13, 066h, 8, 8
	db 04Eh, '-', '_', 055h, '=', '+', 041h, ',', '<'
	db 049h, '.', '>', 04Ah, '/', '?', 04Ch, 03Bh, ':'
	db 052h, 027h, 022h, 05Dh, 05Ch, '|'
	db 076h, 27, 27, 00Dh, 9, 9 ; Escape, Tab
	db 054h, '[', '{', 05Bh, ']', '}', 00Eh, '`', '~'
	db 0
