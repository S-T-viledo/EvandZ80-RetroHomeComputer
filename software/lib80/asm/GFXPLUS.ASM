; C80 extensions. Pack the last-to-first stack into little endian words.
EXTERN gpu_sys_command
gx_unpack:
        ld hl,4
        add hl,sp
gx_popword:
        dec de
        dec de
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(hl)
        ld (de),a
        inc hl
        dec de
        djnz gx_popword
        ret
gx_fail:
        ld hl,112
        ret
gx_ok:
        ld hl,0
        ret
gx_draw:
        ld c,2
gx_send:
        ld l,a
        ld h,0
        push hl
        ld l,c
        push hl
        ld hl,gx_buf
        push hl
        call gpu_sys_command
        pop bc
        pop bc
        pop bc
        ret

gpu_scroll:
        ld de,gx_buf+4
        ld b,2
        call gx_unpack
        call gx_xy
        jp nc,gx_fail
        ld hl,(gx_buf)
        ld a,l
        and 3
        ld de,84
        jr z,gx_aligned
        ex de,hl
        ret
gx_aligned:
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ld (gx_buf),a
        ld hl,(gx_buf+2)
        ld (gx_buf+1),hl
        ld c,0
        ld a,19
        jp gx_send
gx_xy:
        ld hl,(gx_buf)
        ld de,640
        or a
        sbc hl,de
        ret nc
        ld hl,(gx_buf+2)
        ld de,480
        or a
        sbc hl,de
        ret
gpu_cursor:
        ld de,gx_buf+6
        ld b,3
        call gx_unpack
        call gx_xy
        jp nc,gx_fail
        ld a,(gx_buf+3)
        add a,a
        add a,a
        ld hl,gx_buf+1
        or (hl)
        ld b,a
        ld a,(gx_buf+2)
        ld (hl),a
        ld hl,(gx_buf+4)
        ld a,h
        or l
        jr z,gx_hidden
        set 3,b
gx_hidden:
        ld a,b
        ld (gx_buf+2),a
        ld a,17
        ld c,0
        jp gx_send
gpu_tri_fill:
        ld de,gx_buf+14
        ld b,7
        call gx_unpack
        ld a,39
        jp gx_tri
gpu_tri_tex:
        ld de,gx_buf+16
        ld b,8
        call gx_unpack
        ld hl,(gx_buf+14)
        ld a,h
        or l
        ld a,40
        jr z,gx_tri
        ld a,39
        bit 7,h
        jr nz,gx_tri
        ld a,42
gx_tri:
        ld (gx_op),a
        ld hl,gx_buf
        ld b,3
gx_vertex:
        ld de,641
        call gx_below
        jp nc,gx_fail
        ld de,481
        call gx_below
        jp nc,gx_fail
        djnz gx_vertex
        ld a,(gx_op)
        jp gx_draw
gx_below:
        ld a,(hl)
        sub e
        inc hl
        ld a,(hl)
        sbc a,d
        inc hl
        ret
gpu_texture16:
        ld hl,2
        add hl,sp
        ld e,(hl)
        inc hl
        ld d,(hl)
        xor a
        ld (gx_buf),a
        ld (gx_buf+2),a
gx_texloop:
        ld a,(de)
        ld (gx_buf+1),a
        inc de
        push de
        ld c,0
        ld a,41
        call gx_send
        pop de
        ld a,h
        or l
        ret nz
        ld a,(gx_buf)
        inc a
        ld (gx_buf),a
        jr nz,gx_texloop
        ret
gpu_clip:
        ld de,gx_buf+8
        ld b,4
        call gx_unpack
        ld hl,gx_buf+4
        ld de,641
        call gx_below
        jp nc,gx_fail
        ld de,481
        call gx_below
        jp nc,gx_fail
        ld hl,(gx_buf+4)
        ld de,(gx_buf)
        or a
        sbc hl,de
        jp c,gx_fail
        ld hl,(gx_buf+6)
        ld de,(gx_buf+2)
        or a
        sbc hl,de
        jp c,gx_fail
        ld hl,gx_buf
        ld de,gx_clip
        ld bc,8
        ldir
        jp gx_ok

; Clip each axis. Return carry for a completely invisible sprite.
gpu_sprite:
        ld de,gx_buf+14
        ld b,7
        call gx_unpack
        ld hl,gx_buf+4
        ld de,1024
        call gx_below
        jp nc,gx_fail
        ld de,1025
        call gx_below
        jp nc,gx_fail
        ld hl,(gx_buf+4)
        ld a,h
        or l
        jp z,gx_fail
        ld (gx_pitch),hl
        ld hl,(gx_buf+6)
        ld a,h
        or l
        jp z,gx_fail
        ld a,(gx_buf+10)
        cp 16
        jp nc,gx_fail
        push ix
        ld ix,gx_buf
        ld hl,(gx_clip)
        ld de,(gx_clip+4)
        call gx_axis
        jr c,gx_invisible
        ld (gx_skip),hl
        inc ix
        inc ix
        ld hl,(gx_clip+2)
        ld de,(gx_clip+6)
        call gx_axis
        jr c,gx_invisible
        pop ix
        ld b,h
        ld c,l
        ld hl,(gx_buf+8)
        ld de,(gx_skip)
        add hl,de
        ld a,(gx_buf+10)
        adc a,0
        call gx_rows
        ld (gx_buf+8),hl
        ld (gx_buf+10),a
        ld bc,(gx_buf+6)
        dec bc
        call gx_rows
        ld de,(gx_buf+4)
        dec de
        add hl,de
        adc a,0
        cp 16
        jp nc,gx_fail
        ld a,(gx_buf+12)
        ld (gx_buf+11),a
        ld hl,(gx_pitch)
        ld a,l
        ld (gx_buf+12),a
        ld a,h
        rlca
        rlca
        rlca
        rlca
        ld hl,gx_buf+10
        or (hl)
        ld (hl),a
        ld a,18
        jp gx_draw
gx_invisible:
        pop ix
        jp gx_ok
gx_rows:
        ld de,(gx_pitch)
gx_more:
        push af
        ld a,b
        or c
        jr z,gx_last
        pop af
        add hl,de
        adc a,0
        dec bc
        jr gx_more
gx_last:
        pop af
        ret
gx_axis:
        ld (gx_max),de
        ld e,(ix+0)
        ld d,(ix+1)
        or a
        sbc hl,de
        bit 7,d
        jr nz,gx_cut
        jr nc,gx_cut
        ld hl,0
gx_cut:
        push hl
        add hl,de
        ld (ix+0),l
        ld (ix+1),h
        ex de,hl
        ld hl,(gx_max)
        or a
        sbc hl,de
        pop de
        ret c
        ld (gx_max),hl
        ld l,(ix+4)
        ld h,(ix+5)
        or a
        sbc hl,de
        ret c
        ld (gx_skip2),de
        ld de,(gx_max)
        or a
        sbc hl,de
        jr nc,gx_capped
        add hl,de
        ex de,hl
gx_capped:
        ld (ix+4),e
        ld (ix+5),d
        ld hl,(gx_skip2)
        ld a,d
        or e
        ret nz
        scf
        ret
gx_max: dw 0
gx_pitch: dw 0
gx_skip: dw 0
gx_skip2: dw 0
gx_clip: dw 0,0,640,480
gx_op: db 0
gx_buf: ds 20,0

gpu_sprite16_transform:
        ld de,gx_buf+8
        ld b,4
        call gx_unpack
        call gx_xy
        jp nc,gx_fail
        ld hl,gx_buf
        ld de,gx_center
        ld bc,4
        ldir
        ld hl,(gx_buf+4)
        ld de,240
        add hl,de
        ld de,481
        or a
        sbc hl,de
        jp nc,gx_fail
        ld hl,(gx_buf+6)
        ld de,240
        add hl,de
        ld de,481
        or a
        sbc hl,de
        jp nc,gx_fail
        ld hl,(gx_buf+4)
        ld de,(gx_buf+6)
        add hl,de
        ld (gx_b),hl
        ld a,h
        or l
        ld hl,(gx_buf+4)
        or h
        or l
        jp z,gx_fail
        or a
        sbc hl,de
        ld (gx_a),hl
        xor a
        ld (gx_buf+12),a
        ld hl,(gx_center+0)
        ld de,(gx_a)
        or a
        sbc hl,de
        ld (gx_buf+0),hl
        ld hl,(gx_center+2)
        ld de,(gx_b)
        or a
        sbc hl,de
        ld (gx_buf+2),hl
        ld hl,(gx_center+0)
        ld de,(gx_b)
        add hl,de
        ld (gx_buf+4),hl
        ld hl,(gx_center+2)
        ld de,(gx_a)
        or a
        sbc hl,de
        ld (gx_buf+6),hl
        ld hl,(gx_center+0)
        ld de,(gx_b)
        or a
        sbc hl,de
        ld (gx_buf+8),hl
        ld hl,(gx_center+2)
        ld de,(gx_a)
        add hl,de
        ld (gx_buf+10),hl
        ld a,44
        call gx_tri
        ld a,h
        or l
        ret nz
        ld hl,(gx_center+0)
        ld de,(gx_a)
        add hl,de
        ld (gx_buf+0),hl
        ld hl,(gx_center+2)
        ld de,(gx_b)
        add hl,de
        ld (gx_buf+2),hl
        ld hl,(gx_center+0)
        ld de,(gx_b)
        or a
        sbc hl,de
        ld (gx_buf+4),hl
        ld hl,(gx_center+2)
        ld de,(gx_a)
        add hl,de
        ld (gx_buf+6),hl
        ld hl,(gx_center+0)
        ld de,(gx_b)
        add hl,de
        ld (gx_buf+8),hl
        ld hl,(gx_center+2)
        ld de,(gx_a)
        or a
        sbc hl,de
        ld (gx_buf+10),hl
        ld a,45
        jp gx_tri

gx_center: dw 0,0
gx_a: dw 0
gx_b: dw 0
mesh_zclear:
        ld a,4
        ld (gx_buf),a
gx_mesh:
        ld a,43
        jp gx_draw
mesh_matrix:
        ld hl,2
        add hl,sp
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld de,gx_buf+1
        ld bc,9
        ldir
        ld a,2
        ld (gx_buf),a
        jr gx_mesh
mesh_upload:
        ld de,gx_buf+8
        ld b,4
        call gx_unpack
        ld hl,(gx_buf+2)
        ld a,h
        or a
        jp nz,gx_fail
        ld (gx_idx),hl
        ld bc,(gx_buf+4)
        ld a,b
        or c
        jp z,gx_fail
        add hl,bc
        jp c,gx_fail
        ld de,257
        or a
        sbc hl,de
        jp nc,gx_fail
        ld hl,(gx_buf)
        ld a,h
        or l
        jr z,gx_verts
        ld a,1
gx_verts:
        ld (gx_buf),a
        ld hl,(gx_buf+6)
gx_record:
        ld a,(gx_idx)
        ld (gx_buf+1),a
        inc a
        ld (gx_idx),a
        push bc
        ld de,gx_buf+2
        ld bc,4
        ldir
        push hl
        call gx_mesh
        ld a,h
        or l
        pop de
        pop bc
        ret nz
        ex de,hl
        dec bc
        ld a,b
        or c
        jr nz,gx_record
        jp gx_ok
gx_idx: dw 0
mesh_draw:
        ld de,gx_buf+16
        ld b,8
        call gx_unpack
        ld hl,(gx_buf+0)
        ld de,(gx_buf+2)
        ld a,h
        or d
        jp nz,gx_fail
        ld a,e
        or a
        jp z,gx_fail
        add hl,de
        ld de,257
        or a
        sbc hl,de
        jp nc,gx_fail
        ld hl,(gx_buf+4)
        ld de,(gx_buf+6)
        ld a,h
        or d
        jp nz,gx_fail
        ld a,e
        or a
        jp z,gx_fail
        add hl,de
        ld de,257
        or a
        sbc hl,de
        jp nc,gx_fail
        ld hl,(gx_buf+8)
        ld de,3200
        add hl,de
        ld de,6401
        or a
        sbc hl,de
        jp nc,gx_fail
        ld hl,(gx_buf+10)
        ld de,3200
        add hl,de
        ld de,6401
        or a
        sbc hl,de
        jp nc,gx_fail
        ld hl,(gx_buf+12)
        ld de,3200
        add hl,de
        ld de,6401
        or a
        sbc hl,de
        jp nc,gx_fail
        ld a,(gx_buf)
        push af
        ld a,3
        ld (gx_buf),a
        ld a,(gx_buf+2)
        ld (gx_buf+1),a
        ld a,(gx_buf+4)
        ld (gx_buf+2),a
        ld a,(gx_buf+6)
        ld (gx_buf+3),a
        ld a,(gx_buf+8)
        ld (gx_buf+4),a
        ld a,(gx_buf+9)
        ld (gx_buf+5),a
        ld a,(gx_buf+10)
        ld (gx_buf+6),a
        ld a,(gx_buf+11)
        ld (gx_buf+7),a
        ld a,(gx_buf+12)
        ld (gx_buf+8),a
        ld a,(gx_buf+13)
        ld (gx_buf+9),a
        ld a,(gx_buf+14)
        ld (gx_buf+10),a
        ld a,(gx_buf+15)
        ld (gx_buf+11),a
        pop af
        ld (gx_buf+12),a
        jp gx_mesh
PUBLIC C6770755F7363726F6C6C
C6770755F7363726F6C6C:
        JP gpu_scroll
PUBLIC C6770755F637572736F72
C6770755F637572736F72:
        JP gpu_cursor
PUBLIC C6770755F636C6970
C6770755F636C6970:
        JP gpu_clip
PUBLIC C6770755F737072697465
C6770755F737072697465:
        JP gpu_sprite
PUBLIC C6770755F7472695F746578
C6770755F7472695F746578:
        JP gpu_tri_tex
PUBLIC C6770755F7472695F66696C6C
C6770755F7472695F66696C6C:
        JP gpu_tri_fill
PUBLIC C6770755F746578747572653136
C6770755F746578747572653136:
        JP gpu_texture16
PUBLIC C6770755F73707269746531365F7472616E73666F726D
C6770755F73707269746531365F7472616E73666F726D:
        JP gpu_sprite16_transform
PUBLIC C6D6573685F75706C6F6164
C6D6573685F75706C6F6164:
        JP mesh_upload
PUBLIC C6D6573685F64726177
C6D6573685F64726177:
        JP mesh_draw
PUBLIC C6D6573685F6D6174726978
C6D6573685F6D6174726978:
        JP mesh_matrix
PUBLIC C6D6573685F7A636C656172
C6D6573685F7A636C656172:
        JP mesh_zclear

