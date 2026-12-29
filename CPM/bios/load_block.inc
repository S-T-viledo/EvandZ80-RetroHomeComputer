; load_block -- read B consecutive CF sectors into RAM.
;   HL = destination RAM address
;   DE = base CF LBA (16-bit; zero-extended into the 32-bit lba_buf)
;   B  = sector count
;
; The sector count is kept in the SECT_LEFT memory byte (not in B) across the
; cf_read_sector call, because the CF driver clobbers B (cf_read_512 uses BC as
; its 512-byte counter).  Relying on push/pop of B around the call proved
; fragile; an explicit memory counter is robust.
; clobbers AF/BC/DE/HL.
; ---------------------------------------------------------------------------
load_block:
            ld      (dest_buf), hl      ; save destination
            ld      (lba_buf), de       ; lba_buf = base LBA (low 2 bytes)
            ld      hl, lba_buf + 2
            xor     a
            ld      (hl), a             ; high 2 bytes of the LBA = 0
            inc     hl
            ld      (hl), a
            ld      a, b                ; sector count -> memory (asl: no ld (addr),b)
            ld      (sect_left), a
lb_loop:
            ld      hl, lba_buf         ; HL = 4-byte LE LBA pointer
            ld      de, (dest_buf)      ; DE = destination buffer
            call    cf_read_sector      ; carry set on error
            jr      c, lb_fail
            ld      hl, lba_buf         ; LBA += 1 (16-bit low part)
            inc     (hl)
            jr      nz, lb_nocarry
            inc     hl
            inc     (hl)                ; carry into the high LBA byte
lb_nocarry:
            ld      hl, (dest_buf)      ; destination += 512
            ld      de, 512
            add     hl, de
            ld      (dest_buf), hl
            ld      hl, sect_left       ; --sect_left; loop while != 0
            dec     (hl)
            jr      nz, lb_loop
            or      a                   ; carry clear = success
            ret
lb_fail:
            scf
            ret


; load_block workspace
lba_buf:    ds      4               ; current CF LBA (4-byte LE)
dest_buf:   ds      2               ; current destination RAM address (LE)
sect_left:  ds      1               ; sectors remaining in the current load_block
