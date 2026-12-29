; Compact dispatch tables. Each entry is a string pointer plus one byte
; and one word. Code generation is in the handlers, not in this table.
asm_instruction_table:
        defw    ao_section_name
        defb    0
        defw    ao_do_section
        defw    ao_public_name
        defb    0
        defw    ao_do_public
        defw    ao_extern_name
        defb    0
        defw    ao_do_extern
        defw    ai_include
        defb    0
        defw    asm_do_include
        defw    ai_phase
        defb    0
        defw    asm_do_phase
        defw    ai_dephase
        defb    0
        defw    asm_do_dephase
        defw    ai_org
        defb    0
        defw    asm_do_org
        defw    ai_db
        defb    0
        defw    asm_do_db
        defw    ai_defb
        defb    0
        defw    asm_do_db
        defw    ai_dw
        defb    0
        defw    asm_do_dw
        defw    ai_defw
        defb    0
        defw    asm_do_dw
        defw    ai_ds
        defb    0
        defw    asm_do_ds
        defw    ai_defs
        defb    0
        defw    asm_do_ds
        defw    ai_dm
        defb    0
        defw    asm_do_dm
        defw    ai_defm
        defb    0
        defw    asm_do_dm
        defw    ai_nop
        defb    0
        defw    asm_fixed
        defw    ai_halt
        defb    0x76
        defw    asm_fixed
        defw    ai_di
        defb    0xF3
        defw    asm_fixed
        defw    ai_ei
        defb    0xFB
        defw    asm_fixed
        defw    ai_exx
        defb    0xD9
        defw    asm_fixed
        defw    ai_cpl
        defb    0x2F
        defw    asm_fixed
        defw    ai_scf
        defb    0x37
        defw    asm_fixed
        defw    ai_ccf
        defb    0x3F
        defw    asm_fixed
        defw    ai_daa
        defb    0x27
        defw    asm_fixed
        defw    ai_rlca
        defb    7
        defw    asm_fixed
        defw    ai_rrca
        defb    0x0F
        defw    asm_fixed
        defw    ai_rla
        defb    0x17
        defw    asm_fixed
        defw    ai_rra
        defb    0x1F
        defw    asm_fixed
        defw    ai_ret
        defb    0
        defw    asm_ret
        defw    ai_jp
        defb    0
        defw    asm_jump
        defw    ai_call
        defb    0
        defw    asm_call
        defw    ai_jr
        defb    0x18
        defw    asm_relative
        defw    ai_djnz
        defb    0x10
        defw    asm_relative
        defw    ai_ld
        defb    0
        defw    asm_ld
        defw    ai_inc
        defb    4
        defw    asm_inc_dec
        defw    ai_dec
        defb    5
        defw    asm_inc_dec
        defw    ai_push
        defb    0xC5
        defw    asm_push_pop
        defw    ai_pop
        defb    0xC1
        defw    asm_push_pop
        defw    ai_add
        defb    0x80
        defw    asm_alu
        defw    ai_adc
        defb    0x88
        defw    asm_alu
        defw    ai_sub
        defb    0x90
        defw    asm_alu
        defw    ai_sbc
        defb    0x98
        defw    asm_alu
        defw    ai_and
        defb    0xA0
        defw    asm_alu
        defw    ai_xor
        defb    0xA8
        defw    asm_alu
        defw    ai_or
        defb    0xB0
        defw    asm_alu
        defw    ai_cp
        defb    0xB8
        defw    asm_alu
        defw    ai_rst
        defb    0
        defw    asm_rst
        defw    ai_in
        defb    0xDB
        defw    asm_io
        defw    ai_out
        defb    0xD3
        defw    asm_io
        defw    ai_im
        defb    0
        defw    asm_im
        defw    ai_ex
        defb    0
        defw    asm_ex
        defw    ai_rlc
        defb    0
        defw    asm_cb
        defw    ai_rrc
        defb    8
        defw    asm_cb
        defw    ai_rl
        defb    0x10
        defw    asm_cb
        defw    ai_rr
        defb    0x18
        defw    asm_cb
        defw    ai_sla
        defb    0x20
        defw    asm_cb
        defw    ai_sra
        defb    0x28
        defw    asm_cb
        defw    ai_srl
        defb    0x38
        defw    asm_cb
        defw    ai_bit
        defb    0x40
        defw    asm_bit
        defw    ai_res
        defb    0x80
        defw    asm_bit
        defw    ai_set
        defb    0xC0
        defw    asm_bit
        defw    ai_neg
        defb    0x44
        defw    asm_ed_fixed
        defw    ai_retn
        defb    0x45
        defw    asm_ed_fixed
        defw    ai_reti
        defb    0x4D
        defw    asm_ed_fixed
        defw    ai_rrd
        defb    0x67
        defw    asm_ed_fixed
        defw    ai_rld
        defb    0x6F
        defw    asm_ed_fixed
        defw    ai_ldi
        defb    0xA0
        defw    asm_ed_fixed
        defw    ai_cpi
        defb    0xA1
        defw    asm_ed_fixed
        defw    ai_ini
        defb    0xA2
        defw    asm_ed_fixed
        defw    ai_outi
        defb    0xA3
        defw    asm_ed_fixed
        defw    ai_ldd
        defb    0xA8
        defw    asm_ed_fixed
        defw    ai_cpd
        defb    0xA9
        defw    asm_ed_fixed
        defw    ai_ind
        defb    0xAA
        defw    asm_ed_fixed
        defw    ai_outd
        defb    0xAB
        defw    asm_ed_fixed
        defw    ai_ldir
        defb    0xB0
        defw    asm_ed_fixed
        defw    ai_cpir
        defb    0xB1
        defw    asm_ed_fixed
        defw    ai_inir
        defb    0xB2
        defw    asm_ed_fixed
        defw    ai_otir
        defb    0xB3
        defw    asm_ed_fixed
        defw    ai_lddr
        defb    0xB8
        defw    asm_ed_fixed
        defw    ai_cpdr
        defb    0xB9
        defw    asm_ed_fixed
        defw    ai_indr
        defb    0xBA
        defw    asm_ed_fixed
        defw    ai_otdr
        defb    0xBB
        defw    asm_ed_fixed
        defw    0

asm_register_table:
        defw    ar_b
        defb    AK_R8
        defw    0
        defw    ar_c
        defb    AK_R8
        defw    1
        defw    ar_d
        defb    AK_R8
        defw    2
        defw    ar_e
        defb    AK_R8
        defw    3
        defw    ar_h
        defb    AK_R8
        defw    4
        defw    ar_l
        defb    AK_R8
        defw    5
        defw    ar_a
        defb    AK_R8
        defw    7
        defw    ar_i
        defb    AK_R8
        defw    8
        defw    ar_r
        defb    AK_R8
        defw    9
        defw    ar_bc
        defb    AK_R16
        defw    0
        defw    ar_de
        defb    AK_R16
        defw    1
        defw    ar_hl
        defb    AK_R16
        defw    2
        defw    ar_sp
        defb    AK_R16
        defw    3
        defw    ar_ix
        defb    AK_R16
        defw    4
        defw    ar_iy
        defb    AK_R16
        defw    5
        defw    ar_af
        defb    AK_R16
        defw    6
        defw    0
asm_condition_table:
        defw    ac_nz
        defb    1
        defw    0
        defw    ac_z
        defb    1
        defw    1
        defw    ac_nc
        defb    1
        defw    2
        defw    ar_c
        defb    1
        defw    3
        defw    ac_po
        defb    1
        defw    4
        defw    ac_pe
        defb    1
        defw    5
        defw    ac_p
        defb    1
        defw    6
        defw    ac_m
        defb    1
        defw    7
        defw    0

nf_equ_name:    defb 'E','Q','U',0
ao_section_name: defb 'S','E','C','T','I','O','N',0
ao_public_name: defb 'P','U','B','L','I','C',0
ao_extern_name: defb 'E','X','T','E','R','N',0
ai_org:         defb 'O','R','G',0
ai_include:     defb 'I','N','C','L','U','D','E',0
ai_phase:       defb 'P','H','A','S','E',0
ai_dephase:     defb 'D','E','P','H','A','S','E',0
ai_if:          defb 'I','F',0
ai_else:        defb 'E','L','S','E',0
ai_endif:       defb 'E','N','D','I','F',0
ai_db:          defb 'D','B',0
ai_defb:        defb 'D','E','F','B',0
ai_dw:          defb 'D','W',0
ai_defw:        defb 'D','E','F','W',0
ai_ds:          defb 'D','S',0
ai_defs:        defb 'D','E','F','S',0
ai_dm:          defb 'D','M',0
ai_defm:        defb 'D','E','F','M',0
ai_nop:         defb 'N','O','P',0
ai_halt:        defb 'H','A','L','T',0
ai_di:          defb 'D','I',0
ai_ei:          defb 'E','I',0
ai_exx:         defb 'E','X','X',0
ai_cpl:         defb 'C','P','L',0
ai_scf:         defb 'S','C','F',0
ai_ccf:         defb 'C','C','F',0
ai_daa:         defb 'D','A','A',0
ai_rlca:        defb 'R','L','C','A',0
ai_rrca:        defb 'R','R','C','A',0
ai_rla:         defb 'R','L','A',0
ai_rra:         defb 'R','R','A',0
ai_ret:         defb 'R','E','T',0
ai_jp:          defb 'J','P',0
ai_call:        defb 'C','A','L','L',0
ai_jr:          defb 'J','R',0
ai_djnz:        defb 'D','J','N','Z',0
ai_ld:          defb 'L','D',0
ai_inc:         defb 'I','N','C',0
ai_dec:         defb 'D','E','C',0
ai_push:        defb 'P','U','S','H',0
ai_pop:         defb 'P','O','P',0
ai_add:         defb 'A','D','D',0
ai_adc:         defb 'A','D','C',0
ai_sub:         defb 'S','U','B',0
ai_sbc:         defb 'S','B','C',0
ai_and:         defb 'A','N','D',0
ai_xor:         defb 'X','O','R',0
ai_or:          defb 'O','R',0
ai_cp:          defb 'C','P',0
ai_rst:         defb 'R','S','T',0
ai_in:          defb 'I','N',0
ai_out:         defb 'O','U','T',0
ai_im:          defb 'I','M',0
ai_ex:          defb 'E','X',0
ai_rlc:         defb 'R','L','C',0
ai_rrc:         defb 'R','R','C',0
ai_rl:          defb 'R','L',0
ai_rr:          defb 'R','R',0
ai_sla:         defb 'S','L','A',0
ai_sra:         defb 'S','R','A',0
ai_srl:         defb 'S','R','L',0
ai_bit:         defb 'B','I','T',0
ai_res:         defb 'R','E','S',0
ai_set:         defb 'S','E','T',0
ai_neg:         defb 'N','E','G',0
ai_retn:        defb 'R','E','T','N',0
ai_reti:        defb 'R','E','T','I',0
ai_rrd:         defb 'R','R','D',0
ai_rld:         defb 'R','L','D',0
ai_ldi:         defb 'L','D','I',0
ai_cpi:         defb 'C','P','I',0
ai_ini:         defb 'I','N','I',0
ai_outi:        defb 'O','U','T','I',0
ai_ldd:         defb 'L','D','D',0
ai_cpd:         defb 'C','P','D',0
ai_ind:         defb 'I','N','D',0
ai_outd:        defb 'O','U','T','D',0
ai_ldir:        defb 'L','D','I','R',0
ai_cpir:        defb 'C','P','I','R',0
ai_inir:        defb 'I','N','I','R',0
ai_otir:        defb 'O','T','I','R',0
ai_lddr:        defb 'L','D','D','R',0
ai_cpdr:        defb 'C','P','D','R',0
ai_indr:        defb 'I','N','D','R',0
ai_otdr:        defb 'O','T','D','R',0
ar_b:           defb 'B',0
ar_c:           defb 'C',0
ar_d:           defb 'D',0
ar_e:           defb 'E',0
ar_h:           defb 'H',0
ar_l:           defb 'L',0
ar_a:           defb 'A',0
ar_i:           defb 'I',0
ar_r:           defb 'R',0
ar_bc:          defb 'B','C',0
ar_de:          defb 'D','E',0
ar_hl:          defb 'H','L',0
ar_sp:          defb 'S','P',0
ar_ix:          defb 'I','X',0
ar_iy:          defb 'I','Y',0
ar_af:          defb 'A','F',0
ac_nz:          defb 'N','Z',0
ac_z:           defb 'Z',0
ac_nc:          defb 'N','C',0
ac_po:          defb 'P','O',0
ac_pe:          defb 'P','E',0
ac_p:           defb 'P',0
ac_m:           defb 'M',0
