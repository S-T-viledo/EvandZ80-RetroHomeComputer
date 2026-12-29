; Thin boot policy: load raw SHELL.BIN through the public FAT16 file interface.

shell_load_from_cf:
        ld      hl, shell_file_path
        ld      de, 0
        call    fat16_file_open_read
        ret     c
        ld      hl, (FS_FILE_SIZE + 2)
        ld      a, h
        or      l
        jr      nz, shell_loader_too_large
        ld      hl, (FS_FILE_SIZE)
        ld      de, SHELL_END - SHELL_ENTRY + 1
        or      a
        sbc     hl, de
        jr      nc, shell_loader_too_large
        ld      hl, SHELL_ENTRY
        ld      (FS_SHELL_DEST), hl
shell_loader_read_loop:
        ld      de, (FS_SHELL_DEST)
        ld      bc, SECTOR_SIZE
        call    fat16_file_read
        ret     c
        ld      a, h
        or      l
        jr      z, shell_loader_done
        ld      de, (FS_SHELL_DEST)
        add     hl, de
        ld      (FS_SHELL_DEST), hl
        jr      shell_loader_read_loop
shell_loader_done:
        call    fat16_file_close
        xor     a
        ret
shell_loader_too_large:
        call    fat16_file_close
        ld      a, ERR_FS_TOO_LARGE
        scf
        ret

shell_file_path:
        defm    "SHELL.BIN"
        defb    0

; Applications start explicitly through Shell RUN; no automatic boot app.
