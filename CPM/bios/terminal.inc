; Unified FPGA text interface, 80 x 30. Keep serial usable without GPU.
video_init:
	xor a
	ld (vid_col),a
	ld (vid_row),a
	call vid_wait
	ret c
	xor a
	out (44h),a
	call vid_delay
	xor a
	out (40h),a
	call vid_sync
	ret c
	ld a,1
	ld (vid_on),a
	jr vid_clear

dual_output:
	call conout
	ld a,(vid_on)
	or a
	ret z
	push bc
	push de
	push hl
	call vid_put
	pop hl
	pop de
	pop bc
	ret

vid_put:
	call vid_wait
	ret c
	ld a,c
	and 7Fh
	cp 13
	jr z,vid_cr
	cp 10
	jr z,vid_lf
	cp 8
	jr z,vid_bs
	cp 12
	jr z,vid_clear
	cp 32
	ret c
	out (42h),a
	call vid_sync
	ret c
	ld hl,vid_col
	inc (hl)
	ld a,(hl)
	cp 80
	ret c
	ld (hl),0
vid_lf:
	ld hl,vid_row
	ld a,(hl)
	cp 29
	jr z,vid_scroll
	inc (hl)
	jr vid_cursor
vid_scroll:
	ld a,8
	out (40h),a
	call vid_sync
	ret c
	jr vid_cursor
vid_clear:
	xor a
	ld (vid_col),a
	ld (vid_row),a
	inc a
	out (40h),a
	jr vid_sync
vid_cr:
	xor a
	ld (vid_col),a
	jr vid_cursor
vid_bs:
	ld hl,vid_col
	ld a,(hl)
	or a
	ret z
	dec (hl)
vid_cursor:
	ld a,2
	out (40h),a
	call vid_delay
	ld a,(vid_col)
	out (41h),a
	call vid_delay
	ld a,(vid_row)
	out (41h),a
vid_sync:
	call vid_delay
vid_wait:
	ld de,4000h
vid_poll:
	in a,(40h)
	and 0BBh
	cp 81h
	ret z
	dec de
	ld a,d
	or e
	jr nz,vid_poll
	ld (vid_on),a
	scf
	ret
vid_delay:
	ld b,16
vid_pause:
	djnz vid_pause
	ret
vid_on: db 0
vid_col: db 0
vid_row: db 0
