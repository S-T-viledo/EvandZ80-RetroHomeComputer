; Scalar table and independent DIM descriptors (base, rows, columns).
vm_scalar:
        ld e,a
        ld d,0
        push hl
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,de
        ld de,vm_vars
        add hl,de
        ex de,hl
        pop hl
        ret
vm_desc:
        add a,a
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld ix,vm_arrays
        add ix,de
        ret
vm_close:
        call basic_skip
        ld a,(hl)
        cp ')'
        jp nz,vm_error
        inc hl
        ret
vm_indices:
        inc hl
        call basic_expr
        call vm_index
        ld a,(hl)
        cp ','
        jr nz,vm_one
        push de
        inc hl
        call basic_expr
        call vm_index
        ld b,d
        ld c,e
        pop de
        jr vm_both
vm_one:
        ld bc,0
vm_both:
        jp vm_close
vm_index:
        ld a,(num+4)
        or a
        jp nz,vm_bounds
        call num_word
        inc de
        ld a,d
        or e
        jp z,vm_bounds
        ret
vm_bounds:
        ld hl,vm_sub
        jp vm_fail
vm_sub: db "?SUBSCRIPT",13,10,0
vm_dimword: db "DIM",0
vm_dim:
        ld de,vm_dimword
        call basic_match_prefix
        jp c,vm_error
        call basic_variable
        jp c,vm_error
        push af
        call basic_skip
        ld a,(hl)
        cp '('
        jp nz,vm_error
        call vm_indices
        call basic_skip
        ld a,(hl)
        or a
        jp nz,vm_error
        pop af
        push bc
        push de
        call vm_desc
        ld a,(ix+0)
        or (ix+1)
        jp nz,vm_bounds
        pop de
        pop bc
        push bc
        push de
        ld a,b
        or c
        jr nz,vm_matrix
        inc bc
vm_matrix:
        call vm_product
        call vm_bytes
        ex de,hl
        ld hl,(vm_heap)
        or a
        sbc hl,de
        jp c,vm_full
        push hl
        ld de,(vm_end)
        or a
        sbc hl,de
        jp c,vm_full
        pop hl
        ld (ix+0),l
        ld (ix+1),h
        pop de
        ld (ix+2),e
        ld (ix+3),d
        pop bc
        ld (ix+4),c
        ld (ix+5),b
        ld de,(vm_heap)
        ld (vm_heap),hl
vm_zero:
        ld (hl),0
        inc hl
        ld a,h
        cp d
        jr nz,vm_zero
        ld a,l
        cp e
        jr nz,vm_zero
        xor a
        ret
vm_ref:
        call basic_variable
        jp c,vm_error
        push af
        call basic_skip
        ld a,(hl)
        cp '('
        jr z,vm_element
        pop af
        jp vm_scalar
vm_element:
        call vm_indices
        pop af
        push hl
        push bc
        push de
        call vm_desc
        pop de
        pop bc
        ld l,(ix+2)
        ld h,(ix+3)
        or a
        sbc hl,de
        jp c,vm_bounds
        dec de
        ld l,(ix+4)
        ld h,(ix+5)
        ld a,h
        or l
        jr nz,vm_two
        ld a,b
        or c
        jp nz,vm_bounds
        ex de,hl
        jr vm_offset
vm_two:
        ld a,b
        or c
        jp z,vm_bounds
        push hl
        or a
        sbc hl,bc
        jp c,vm_bounds
        dec bc
        pop hl
        push bc
        ld b,h
        ld c,l
        call vm_product
        pop bc
        add hl,bc
vm_offset:
        call vm_bytes
        ld e,(ix+0)
        ld d,(ix+1)
        add hl,de
        ex de,hl
        pop hl
        ret
vm_product:
        ld hl,0
vm_mult:
        srl b
        rr c
        jr nc,vm_skipadd
        add hl,de
        jp c,vm_full
vm_skipadd:
        ld a,b
        or c
        ret z
        sla e
        rl d
        jp c,vm_full
        jr vm_mult
vm_bytes:
        ld d,h
        ld e,l
        add hl,hl
        jp c,vm_full
        add hl,hl
        jp c,vm_full
        add hl,de
        jp c,vm_full
        ret
