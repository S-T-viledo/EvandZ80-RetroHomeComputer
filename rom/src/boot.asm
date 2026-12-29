; Z80 OS V1 fixed Boot ROM
; Non-destructive hardware/RAM check, CF 8-bit initialization, MBR FAT16
; discovery, OS.BIN FAT-chain loading/CRC, and RAM handoff after ROM disable.

        org     0x0000
        include "frozen_boot_contract.inc"

; ROM-stage RAM workspace. ROM is still mapped at 0000h-3FFFh.
SECTOR_BUFFER           equ 0xC000
PARTITION_LBA           equ 0xC200
PARTITION_SECTORS       equ 0xC204
PARTITION_TYPE          equ 0xC208
PARTITION_INDEX         equ 0xC209
CF_LAST_STATUS          equ 0xC20A
CF_LAST_ERROR           equ 0xC20B
BOOT_ERROR              equ 0xC20C

FS_SECTORS_PER_CLUSTER  equ 0xC20D
FIRST_FAT_LBA           equ 0xC210
ROOT_DIR_LBA            equ 0xC214
ROOT_SCAN_LBA           equ 0xC218
DATA_AREA_LBA           equ 0xC21C
ROOT_DIR_SECTORS        equ 0xC220
OS_FIRST_CLUSTER        equ 0xC222
OS_FILE_SIZE            equ 0xC224
ROOT_SCAN_SECTORS       equ 0xC228
ROOT_SCAN_ENTRIES       equ 0xC22A
OS_PAYLOAD_SIZE         equ 0xC22C
OS_BSS_SIZE             equ 0xC22E
OS_ENTRY_OFFSET         equ 0xC230
OS_EXPECTED_CRC         equ 0xC232
OS_CRC_STATE            equ 0xC234
OS_BYTES_LEFT           equ 0xC236
OS_DEST_PTR             equ 0xC238
OS_CURRENT_CLUSTER      equ 0xC23A
OS_CURRENT_LBA          equ 0xC23C
OS_SECTORS_LEFT         equ 0xC240
FAT_LOOKUP_LBA          equ 0xC244
FAT_ENTRY_OFFSET        equ 0xC248
OS_ENTRY_ADDRESS        equ 0xC24A
ROM_TRAMPOLINE_ADDR     equ 0xC600
KERNEL_LOAD_BASE        equ KERNEL_BASE
BOOT_KERNEL_IMAGE_LIMIT equ 0xFD00     ; loader ceiling; kernel may reserve less
ROM_STACK_TOP           equ 0xFDF0

        jp      reset_handler
        defs    SYSCALL_VECTOR - $, 0xFF
        jp      boot_syscall_unavailable
        defs    IM1_VECTOR - $, 0xFF
        reti
        defs    NMI_VECTOR - $, 0xFF
        retn

reset_handler:
        jp      boot_start

boot_syscall_unavailable:
        ret

        defs    SHELL_ENTRY - $, 0xFF

boot_start:
        di
        ld      sp, ROM_STACK_TOP
        xor     a
        ld      (CF_LAST_STATUS), a
        ld      (CF_LAST_ERROR), a
        ld      (BOOT_ERROR), a
        call    sio_a_init

        ld      hl, msg_banner
        call    sio_puts
        call    ram_test
        jr      c, boot_ram_failed
        ld      hl, msg_ram_ok
        call    sio_puts

        call    cf_init_8bit
        jp      c, boot_fail_current
        ld      hl, msg_cf_ok
        call    sio_puts

        xor     a
        ld      (PARTITION_LBA + 0), a
        ld      (PARTITION_LBA + 1), a
        ld      (PARTITION_LBA + 2), a
        ld      (PARTITION_LBA + 3), a
        ld      hl, PARTITION_LBA
        ld      de, SECTOR_BUFFER
        call    cf_read_sector
        jp      c, boot_fail_current

        call    validate_sector_signature
        jr      c, boot_mbr_signature_failed
        ld      hl, msg_mbr_ok
        call    sio_puts

        call    find_fat16_partition
        jr      c, boot_no_partition
        call    print_partition

        ld      hl, PARTITION_LBA
        ld      de, SECTOR_BUFFER
        call    cf_read_sector
        jp      c, boot_fail_current
        call    validate_bpb
        jp      c, boot_fail_current
        call    print_bpb

        call    fat16_compute_layout
        call    print_fat16_layout
        call    fat16_find_os_bin
        jp      c, boot_fail_current
        call    print_os_entry

        call    fat16_load_os_bin
        jp      c, boot_fail_current
        call    print_os_loaded
        call    copy_and_verify_trampoline
        jp      c, boot_fail_current
        ld      hl, msg_disable_rom
        call    sio_puts
        jp      ROM_TRAMPOLINE_ADDR

boot_stop:
        jp      boot_stop

boot_ram_failed:
        ld      a, ERR_RAM_TEST
        jr      boot_fail_a
boot_mbr_signature_failed:
        ld      a, ERR_MBR_SIGNATURE
        jr      boot_fail_a
boot_no_partition:
        ld      a, ERR_MBR_NO_FAT16
boot_fail_a:
        ld      (BOOT_ERROR), a
boot_fail_current:
        ld      hl, msg_fail
        call    sio_puts
        ld      a, (BOOT_ERROR)
        call    sio_hex8
        ld      hl, msg_status
        call    sio_puts
        ld      a, (CF_LAST_STATUS)
        call    sio_hex8
        ld      hl, msg_error
        call    sio_puts
        ld      a, (CF_LAST_ERROR)
        call    sio_hex8
        call    sio_crlf
        jp      boot_stop

; Test one byte in each of three RAM banks, restoring its original contents.
ram_test:
        ld      hl, 0x4000
        call    ram_test_byte
        ret     c
        ld      hl, 0x8000
        call    ram_test_byte
        ret     c
        ld      hl, 0xC000
        jp      ram_test_byte

ram_test_byte:
        ld      a, (hl)
        ld      d, a
        ld      (hl), 0xAA
        ld      a, (hl)
        cp      0xAA
        jr      nz, ram_test_restore_fail
        ld      (hl), 0x55
        ld      a, (hl)
        cp      0x55
        jr      nz, ram_test_restore_fail
        ld      a, d
        ld      (hl), a
        or      a
        ret
ram_test_restore_fail:
        ld      a, d
        ld      (hl), a
        scf
        ret

validate_sector_signature:
        ld      a, (SECTOR_BUFFER + SECTOR_SIGNATURE_OFF)
        cp      SECTOR_SIGNATURE_0
        jr      nz, sector_signature_bad
        ld      a, (SECTOR_BUFFER + SECTOR_SIGNATURE_OFF + 1)
        cp      SECTOR_SIGNATURE_1
        jr      nz, sector_signature_bad
        or      a
        ret
sector_signature_bad:
        scf
        ret

; Return the first non-empty FAT16 primary partition.
find_fat16_partition:
        ld      hl, SECTOR_BUFFER + MBR_PARTITION_TABLE_OFF
        ld      b, MBR_PRIMARY_COUNT
        ld      c, 1
find_partition_loop:
        push    hl
        ld      de, MBR_PART_TYPE_OFF
        add     hl, de
        ld      a, (hl)
        cp      PART_TYPE_FAT16_SMALL
        jr      z, partition_type_ok
        cp      PART_TYPE_FAT16
        jr      z, partition_type_ok
        cp      PART_TYPE_FAT16_LBA
        jr      z, partition_type_ok
        pop     hl
        jr      partition_next

partition_type_ok:
        ld      (PARTITION_TYPE), a
        pop     hl
        push    bc
        push    hl
        ld      de, MBR_PART_LBA_OFF
        add     hl, de
        ld      de, PARTITION_LBA
        ld      bc, 4
        ldir
        pop     hl
        ld      de, MBR_PART_SECTORS_OFF
        add     hl, de
        ld      de, PARTITION_SECTORS
        ld      bc, 4
        ldir
        pop     bc

        ; HL now already points to the next 16-byte entry. Preserve it while
        ; validating the copied LBA and size fields.
        push    hl
        push    bc
        ld      hl, PARTITION_LBA
        call    dword_nonzero
        pop     bc
        jr      z, partition_candidate_next
        push    bc
        ld      hl, PARTITION_SECTORS
        call    dword_nonzero
        pop     bc
        jr      z, partition_candidate_next
        ld      a, c
        ld      (PARTITION_INDEX), a
        pop     hl
        or      a
        ret

partition_candidate_next:
        pop     hl
        inc     c
        djnz    find_partition_loop
        scf
        ret

partition_next:
        ld      de, MBR_PARTITION_SIZE
        add     hl, de
        inc     c
        djnz    find_partition_loop
        scf
        ret

; Z flag means all four bytes at HL are zero.
dword_nonzero:
        ld      b, 4
        xor     a
dword_nonzero_loop:
        or      (hl)
        inc     hl
        djnz    dword_nonzero_loop
        ret

validate_bpb:
        call    validate_sector_signature
        jr      c, bpb_bad_signature

        ld      a, (SECTOR_BUFFER + BPB_BYTES_PER_SECTOR)
        or      a
        jr      nz, bpb_bad_sector_size
        ld      a, (SECTOR_BUFFER + BPB_BYTES_PER_SECTOR + 1)
        cp      2
        jr      nz, bpb_bad_sector_size

        ld      a, (SECTOR_BUFFER + BPB_SECTORS_PER_CLUSTER)
        or      a
        jr      z, bpb_bad_cluster_size
        ld      b, a
        dec     a
        and     b
        jr      nz, bpb_bad_cluster_size
        ld      a, b
        cp      129
        jr      nc, bpb_bad_cluster_size

        ld      hl, SECTOR_BUFFER + BPB_RESERVED_SECTORS
        call    word_nonzero
        jr      z, bpb_bad_reserved

        ld      a, (SECTOR_BUFFER + BPB_FAT_COUNT)
        or      a
        jr      z, bpb_bad_fat_count
        cp      3
        jr      nc, bpb_bad_fat_count

        ld      hl, SECTOR_BUFFER + BPB_ROOT_ENTRY_COUNT
        call    word_nonzero
        jr      z, bpb_bad_root_entries

        ld      hl, SECTOR_BUFFER + BPB_SECTORS_PER_FAT_16
        call    word_nonzero
        jr      z, bpb_bad_fat_size

        ld      hl, SECTOR_BUFFER + BPB_TOTAL_SECTORS_16
        call    word_nonzero
        jr      nz, bpb_valid
        ld      hl, SECTOR_BUFFER + BPB_TOTAL_SECTORS_32
        call    dword_nonzero
        jr      z, bpb_bad_total_sectors
bpb_valid:
        or      a
        ret

bpb_bad_signature:
        ld      a, ERR_VBR_SIGNATURE
        jr      bpb_fail
bpb_bad_sector_size:
        ld      a, ERR_BPB_SECTOR_SIZE
        jr      bpb_fail
bpb_bad_cluster_size:
        ld      a, ERR_BPB_CLUSTER_SIZE
        jr      bpb_fail
bpb_bad_reserved:
        ld      a, ERR_BPB_RESERVED
        jr      bpb_fail
bpb_bad_fat_count:
        ld      a, ERR_BPB_FAT_COUNT
        jr      bpb_fail
bpb_bad_root_entries:
        ld      a, ERR_BPB_ROOT_ENTRIES
        jr      bpb_fail
bpb_bad_fat_size:
        ld      a, ERR_BPB_FAT_SIZE
        jr      bpb_fail
bpb_bad_total_sectors:
        ld      a, ERR_BPB_TOTAL_SECTORS
bpb_fail:
        ld      (BOOT_ERROR), a
        scf
        ret

; Z flag means the little-endian word at HL is zero.
word_nonzero:
        ld      a, (hl)
        inc     hl
        or      (hl)
        ret

print_partition:
        ld      hl, msg_partition
        call    sio_puts
        ld      a, (PARTITION_INDEX)
        call    sio_hex8
        ld      hl, msg_type
        call    sio_puts
        ld      a, (PARTITION_TYPE)
        call    sio_hex8
        ld      hl, msg_lba
        call    sio_puts
        ld      hl, PARTITION_LBA
        call    sio_hex_dword_le
        ld      hl, msg_sectors
        call    sio_puts
        ld      hl, PARTITION_SECTORS
        call    sio_hex_dword_le
        call    sio_crlf
        ret

print_bpb:
        ld      hl, msg_bpb_ok
        call    sio_puts
        ld      hl, msg_bps
        call    sio_puts
        ld      hl, SECTOR_BUFFER + BPB_BYTES_PER_SECTOR
        call    sio_hex_word_le
        ld      hl, msg_spc
        call    sio_puts
        ld      a, (SECTOR_BUFFER + BPB_SECTORS_PER_CLUSTER)
        call    sio_hex8
        ld      hl, msg_reserved
        call    sio_puts
        ld      hl, SECTOR_BUFFER + BPB_RESERVED_SECTORS
        call    sio_hex_word_le
        ld      hl, msg_fats
        call    sio_puts
        ld      a, (SECTOR_BUFFER + BPB_FAT_COUNT)
        call    sio_hex8
        ld      hl, msg_root
        call    sio_puts
        ld      hl, SECTOR_BUFFER + BPB_ROOT_ENTRY_COUNT
        call    sio_hex_word_le
        ld      hl, msg_spf
        call    sio_puts
        ld      hl, SECTOR_BUFFER + BPB_SECTORS_PER_FAT_16
        call    sio_hex_word_le
        call    sio_crlf
        ret

; Derive the FAT16 region LBAs from the selected partition and its BPB.
fat16_compute_layout:
        ld      a, (SECTOR_BUFFER + BPB_SECTORS_PER_CLUSTER)
        ld      (FS_SECTORS_PER_CLUSTER), a
        ld      hl, PARTITION_LBA
        ld      de, FIRST_FAT_LBA
        call    copy_dword
        ld      a, (SECTOR_BUFFER + BPB_RESERVED_SECTORS)
        ld      c, a
        ld      a, (SECTOR_BUFFER + BPB_RESERVED_SECTORS + 1)
        ld      b, a
        ld      hl, FIRST_FAT_LBA
        call    add_bc_to_dword

        ld      hl, FIRST_FAT_LBA
        ld      de, ROOT_DIR_LBA
        call    copy_dword
        ld      a, (SECTOR_BUFFER + BPB_FAT_COUNT)
        ld      d, a
fat16_add_fat_loop:
        ld      a, (SECTOR_BUFFER + BPB_SECTORS_PER_FAT_16)
        ld      c, a
        ld      a, (SECTOR_BUFFER + BPB_SECTORS_PER_FAT_16 + 1)
        ld      b, a
        ld      hl, ROOT_DIR_LBA
        call    add_bc_to_dword
        dec     d
        jr      nz, fat16_add_fat_loop

        ; Root directory contains 16 entries per 512-byte sector.
        ld      hl, (SECTOR_BUFFER + BPB_ROOT_ENTRY_COUNT)
        ld      de, 15
        add     hl, de
        srl     h
        rr      l
        srl     h
        rr      l
        srl     h
        rr      l
        srl     h
        rr      l
        ld      (ROOT_DIR_SECTORS), hl

        ld      hl, ROOT_DIR_LBA
        ld      de, DATA_AREA_LBA
        call    copy_dword
        ld      bc, (ROOT_DIR_SECTORS)
        ld      hl, DATA_AREA_LBA
        jp      add_bc_to_dword

print_fat16_layout:
        ld      hl, msg_first_fat
        call    sio_puts
        ld      hl, FIRST_FAT_LBA
        call    sio_hex_dword_le
        ld      hl, msg_root_lba
        call    sio_puts
        ld      hl, ROOT_DIR_LBA
        call    sio_hex_dword_le
        ld      hl, msg_root_sectors
        call    sio_puts
        ld      hl, ROOT_DIR_SECTORS
        call    sio_hex_word_le
        ld      hl, msg_data_lba
        call    sio_puts
        ld      hl, DATA_AREA_LBA
        call    sio_hex_dword_le
        call    sio_crlf
        ret

; Scan only the fixed FAT16 root directory. Carry set returns a stable error.
fat16_find_os_bin:
        ld      hl, ROOT_DIR_LBA
        ld      de, ROOT_SCAN_LBA
        call    copy_dword
        ld      hl, (ROOT_DIR_SECTORS)
        ld      (ROOT_SCAN_SECTORS), hl
        ld      hl, (SECTOR_BUFFER + BPB_ROOT_ENTRY_COUNT)
        ld      (ROOT_SCAN_ENTRIES), hl

fat16_root_sector_loop:
        ld      hl, ROOT_SCAN_SECTORS
        call    word_nonzero
        jp      z, fat16_os_not_found
        ld      hl, ROOT_SCAN_LBA
        ld      de, SECTOR_BUFFER
        call    cf_read_sector
        ret     c

        ld      hl, SECTOR_BUFFER
        ld      c, 16
fat16_root_entry_loop:
        push    hl
        ld      hl, ROOT_SCAN_ENTRIES
        call    word_nonzero
        pop     hl
        jp      z, fat16_os_not_found

        ld      a, (hl)
        or      a
        jp      z, fat16_os_not_found    ; 00h terminates the directory
        cp      0xE5
        jr      z, fat16_root_entry_next ; deleted entry

        push    hl
        ld      de, 11
        add     hl, de
        ld      a, (hl)
        pop     hl
        cp      0x0F
        jr      z, fat16_root_entry_next ; VFAT long-name entry
        and     0x18
        jr      nz, fat16_root_entry_next ; volume label or subdirectory

        push    hl
        push    bc
        ld      de, os_short_name
        ld      b, 11
fat16_compare_name:
        ld      a, (de)
        cp      (hl)
        jr      nz, fat16_name_mismatch
        inc     de
        inc     hl
        djnz    fat16_compare_name
        pop     bc
        pop     hl
        jr      fat16_os_found
fat16_name_mismatch:
        pop     bc
        pop     hl

fat16_root_entry_next:
        push    hl
        ld      hl, ROOT_SCAN_ENTRIES
        call    decrement_word
        pop     hl
        ld      de, 32
        add     hl, de
        dec     c
        jr      nz, fat16_root_entry_loop

        ld      hl, ROOT_SCAN_LBA
        call    increment_dword
        ld      hl, ROOT_SCAN_SECTORS
        call    decrement_word
        jr      fat16_root_sector_loop

fat16_os_found:
        push    hl
        ld      de, 26
        add     hl, de
        ld      a, (hl)
        ld      (OS_FIRST_CLUSTER + 0), a
        inc     hl
        ld      a, (hl)
        ld      (OS_FIRST_CLUSTER + 1), a
        pop     hl
        ld      de, 28
        add     hl, de
        ld      de, OS_FILE_SIZE
        ld      bc, 4
        ldir

        ld      hl, (OS_FIRST_CLUSTER)
        ld      a, h
        or      a
        jr      nz, fat16_os_cluster_ok
        ld      a, l
        cp      2
        jr      c, fat16_os_bad_entry
fat16_os_cluster_ok:
        ld      hl, OS_FILE_SIZE
        call    dword_nonzero
        jr      z, fat16_os_bad_entry
        or      a
        ret

fat16_os_not_found:
        ld      a, ERR_OS_NOT_FOUND
        ld      (BOOT_ERROR), a
        scf
        ret
fat16_os_bad_entry:
        ld      a, ERR_OS_BAD_ENTRY
        ld      (BOOT_ERROR), a
        scf
        ret

print_os_entry:
        ld      hl, msg_os_found
        call    sio_puts
        ld      hl, OS_FIRST_CLUSTER
        call    sio_hex_word_le
        ld      hl, msg_os_size
        call    sio_puts
        ld      hl, OS_FILE_SIZE
        call    sio_hex_dword_le
        call    sio_crlf
        ret

copy_dword:
        push    bc
        ld      bc, 4
        ldir
        pop     bc
        ret

; Add unsigned BC to the little-endian dword at HL.
add_bc_to_dword:
        ld      a, (hl)
        add     a, c
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, b
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, 0
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, 0
        ld      (hl), a
        ret

increment_dword:
        ld      b, 4
increment_dword_loop:
        ld      a, (hl)
        inc     a
        ld      (hl), a
        ret     nz
        inc     hl
        djnz    increment_dword_loop
        ret

decrement_word:
        ld      a, (hl)
        sub     1
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        sbc     a, 0
        ld      (hl), a
        ret

; Load the OS.BIN payload to D000h, following a fragmented FAT16 cluster chain.
fat16_load_os_bin:
        ld      hl, (OS_FIRST_CLUSTER)
        ld      (OS_CURRENT_CLUSTER), hl
        call    fat16_cluster_to_lba
        ld      a, (FS_SECTORS_PER_CLUSTER)
        ld      (OS_SECTORS_LEFT), a

        ld      hl, OS_CURRENT_LBA
        ld      de, SECTOR_BUFFER
        call    cf_read_sector
        ret     c
        call    validate_os_header
        ret     c

        ld      hl, 0xFFFF
        ld      (OS_CRC_STATE), hl
        ld      hl, (OS_PAYLOAD_SIZE)
        ld      (OS_BYTES_LEFT), hl
        ld      hl, KERNEL_LOAD_BASE
        ld      (OS_DEST_PTR), hl

        ld      hl, SECTOR_BUFFER + BIN_HEADER_SIZE
        ld      bc, SECTOR_SIZE - BIN_HEADER_SIZE
        call    copy_payload_chunk
        jr      fat16_load_after_sector

fat16_load_next_sector:
        ld      hl, OS_CURRENT_LBA
        ld      de, SECTOR_BUFFER
        call    cf_read_sector
        ret     c
        ld      hl, SECTOR_BUFFER
        ld      bc, SECTOR_SIZE
        call    copy_payload_chunk

fat16_load_after_sector:
        ld      hl, OS_BYTES_LEFT
        call    word_nonzero
        jr      z, fat16_load_complete

        ld      a, (OS_SECTORS_LEFT)
        dec     a
        ld      (OS_SECTORS_LEFT), a
        jr      z, fat16_load_next_cluster
        ld      hl, OS_CURRENT_LBA
        call    increment_dword
        jr      fat16_load_next_sector

fat16_load_next_cluster:
        call    fat16_get_next_cluster
        ret     c
        call    fat16_cluster_to_lba
        ld      a, (FS_SECTORS_PER_CLUSTER)
        ld      (OS_SECTORS_LEFT), a
        jr      fat16_load_next_sector

fat16_load_complete:
        ld      hl, (OS_CRC_STATE)
        ld      de, (OS_EXPECTED_CRC)
        or      a
        sbc     hl, de
        jr      nz, fat16_crc_failed

        ; BSS immediately follows the payload and is not present in OS.BIN.
        ld      de, (OS_DEST_PTR)
        ld      bc, (OS_BSS_SIZE)
        ld      a, b
        or      c
        jr      z, fat16_load_success
        xor     a
fat16_clear_bss_loop:
        ld      (de), a
        inc     de
        dec     bc
        ld      h, a
        ld      a, b
        or      c
        ld      a, h
        jr      nz, fat16_clear_bss_loop
fat16_load_success:
        or      a
        ret

fat16_crc_failed:
        ld      a, ERR_OS_CRC
        ld      (BOOT_ERROR), a
        scf
        ret

validate_os_header:
        ld      a, (SECTOR_BUFFER + 0)
        cp      OS_MAGIC_0
        jp      nz, os_header_failed
        ld      a, (SECTOR_BUFFER + 1)
        cp      OS_MAGIC_1
        jp      nz, os_header_failed
        ld      a, (SECTOR_BUFFER + 2)
        cp      OS_MAGIC_2
        jp      nz, os_header_failed
        ld      a, (SECTOR_BUFFER + 3)
        cp      OS_MAGIC_3
        jp      nz, os_header_failed
        ld      a, (SECTOR_BUFFER + BIN_OFF_VERSION)
        cp      BIN_FORMAT_VERSION
        jp      nz, os_header_failed
        ld      a, (SECTOR_BUFFER + BIN_OFF_HEADER_SIZE)
        cp      BIN_HEADER_SIZE
        jp      nz, os_header_failed
        ld      a, (SECTOR_BUFFER + BIN_OFF_FLAGS)
        ld      b, a
        ld      a, (SECTOR_BUFFER + BIN_OFF_FLAGS + 1)
        or      b
        jp      nz, os_header_failed

        ld      hl, (SECTOR_BUFFER + BIN_OFF_PAYLOAD_SIZE)
        ld      (OS_PAYLOAD_SIZE), hl
        ld      a, h
        or      l
        jp      z, os_file_size_failed
        ld      hl, (SECTOR_BUFFER + BIN_OFF_BSS_SIZE)
        ld      (OS_BSS_SIZE), hl
        ld      hl, (SECTOR_BUFFER + BIN_OFF_ENTRY_OFFSET)
        ld      (OS_ENTRY_OFFSET), hl
        ld      hl, (SECTOR_BUFFER + BIN_OFF_CRC16)
        ld      (OS_EXPECTED_CRC), hl

        ; Current V1 loader deliberately supports files below 64 KiB only.
        ld      a, (OS_FILE_SIZE + 2)
        ld      b, a
        ld      a, (OS_FILE_SIZE + 3)
        or      b
        jp      nz, os_file_size_failed
        ld      hl, (OS_PAYLOAD_SIZE)
        ld      de, BIN_HEADER_SIZE
        add     hl, de
        jp      c, os_file_size_failed
        ld      de, (OS_FILE_SIZE)
        or      a
        sbc     hl, de
        jp      nz, os_file_size_failed

        ; Entry must lie inside the payload.
        ld      hl, (OS_ENTRY_OFFSET)
        ld      de, (OS_PAYLOAD_SIZE)
        or      a
        sbc     hl, de
        jp      nc, os_header_failed

        ; The generic ROM accepts kernels below FD00h. Each kernel version may
        ; impose a smaller internal code/runtime boundary in its own ABI.
        ld      hl, (OS_PAYLOAD_SIZE)
        ld      de, (OS_BSS_SIZE)
        add     hl, de
        jp      c, os_load_range_failed
        ld      de, BOOT_KERNEL_IMAGE_LIMIT - KERNEL_LOAD_BASE
        or      a
        sbc     hl, de
        jr      c, os_load_range_ok
        jp      nz, os_load_range_failed
os_load_range_ok:
        ld      hl, KERNEL_LOAD_BASE
        ld      de, (OS_ENTRY_OFFSET)
        add     hl, de
        ld      (OS_ENTRY_ADDRESS), hl
        or      a
        ret

os_header_failed:
        ld      a, ERR_OS_HEADER
        jr      os_validation_fail
os_file_size_failed:
        ld      a, ERR_OS_FILE_SIZE
        jr      os_validation_fail
os_load_range_failed:
        ld      a, ERR_OS_LOAD_RANGE
os_validation_fail:
        ld      (BOOT_ERROR), a
        scf
        ret

; Copy up to BC payload bytes from HL, updating destination, remaining count,
; and CRC-16/CCITT-FALSE. Stops early when the payload is complete.
copy_payload_chunk:
copy_payload_chunk_loop:
        ld      a, b
        or      c
        ret     z
        ld      a, (OS_BYTES_LEFT + 0)
        ld      d, a
        ld      a, (OS_BYTES_LEFT + 1)
        or      d
        ret     z
        ld      a, (hl)
        call    crc16_update_a
        ld      de, (OS_DEST_PTR)
        ld      (de), a
        inc     de
        ld      (OS_DEST_PTR), de
        inc     hl
        push    hl
        ld      hl, OS_BYTES_LEFT
        call    decrement_word
        pop     hl
        dec     bc
        jr      copy_payload_chunk_loop

crc16_update_a:
        push    af
        push    bc
        push    de
        push    hl
        ld      e, a
        ld      hl, (OS_CRC_STATE)
        ld      a, e
        xor     h
        ld      h, a
        ld      b, 8
crc16_update_bit:
        add     hl, hl
        jr      nc, crc16_update_no_xor
        ld      a, h
        xor     0x10
        ld      h, a
        ld      a, l
        xor     0x21
        ld      l, a
crc16_update_no_xor:
        djnz    crc16_update_bit
        ld      (OS_CRC_STATE), hl
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Convert OS_CURRENT_CLUSTER to its first data-sector LBA.
fat16_cluster_to_lba:
        ld      hl, DATA_AREA_LBA
        ld      de, OS_CURRENT_LBA
        call    copy_dword
        ld      bc, (OS_CURRENT_CLUSTER)
        dec     bc
        dec     bc
        ld      a, (FS_SECTORS_PER_CLUSTER)
        ld      d, a
fat16_cluster_lba_loop:
        ld      hl, OS_CURRENT_LBA
        call    add_bc_to_dword
        dec     d
        jr      nz, fat16_cluster_lba_loop
        ret

; Read one FAT16 entry for OS_CURRENT_CLUSTER and validate the next cluster.
fat16_get_next_cluster:
        ld      hl, (OS_CURRENT_CLUSTER)
        ld      a, l
        add     a, a
        ld      (FAT_ENTRY_OFFSET + 0), a
        ld      a, 0
        adc     a, 0
        ld      (FAT_ENTRY_OFFSET + 1), a
        ld      c, h
        ld      b, 0
        ld      hl, FIRST_FAT_LBA
        ld      de, FAT_LOOKUP_LBA
        call    copy_dword
        ld      hl, FAT_LOOKUP_LBA
        call    add_bc_to_dword
        ld      hl, FAT_LOOKUP_LBA
        ld      de, SECTOR_BUFFER
        call    cf_read_sector
        ret     c

        ld      hl, SECTOR_BUFFER
        ld      de, (FAT_ENTRY_OFFSET)
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)

        ld      a, d
        cp      0xFF
        jr      nz, fat16_next_not_ffxx
        ld      a, e
        cp      0xF0
        jr      nc, fat16_chain_failed
fat16_next_not_ffxx:
        ld      a, d
        or      a
        jr      nz, fat16_next_valid
        ld      a, e
        cp      2
        jr      c, fat16_chain_failed
fat16_next_valid:
        ld      (OS_CURRENT_CLUSTER), de
        or      a
        ret

fat16_chain_failed:
        ld      a, ERR_OS_FAT_CHAIN
        ld      (BOOT_ERROR), a
        scf
        ret

print_os_loaded:
        ld      hl, msg_os_header_ok
        call    sio_puts
        ld      hl, OS_PAYLOAD_SIZE
        call    sio_hex_word_le
        ld      hl, msg_os_crc
        call    sio_puts
        ld      hl, OS_CRC_STATE
        call    sio_hex_word_le
        call    sio_crlf
        ret

copy_and_verify_trampoline:
        ld      hl, rom_trampoline_source
        ld      de, ROM_TRAMPOLINE_ADDR
        ld      bc, rom_trampoline_end - rom_trampoline_source
        ldir
        ld      hl, rom_trampoline_source
        ld      de, ROM_TRAMPOLINE_ADDR
        ld      bc, rom_trampoline_end - rom_trampoline_source
verify_trampoline_loop:
        ld      a, (de)
        cp      (hl)
        jr      nz, trampoline_failed
        inc     hl
        inc     de
        dec     bc
        ld      a, b
        or      c
        jr      nz, verify_trampoline_loop
        or      a
        ret
trampoline_failed:
        ld      a, ERR_ROM_TRAMPOLINE
        ld      (BOOT_ERROR), a
        scf
        ret

; This block is copied verbatim to C600h. It contains no calls or relative
; branches, so execution remains valid immediately after the ROM disappears.
rom_trampoline_source:
        di
        ld      a, ROM_DISABLE_VALUE
        out     (ROM_DISABLE_PORT), a
        ld      a, 0xC3
        ld      (RESET_VECTOR), a
        ld      hl, KERNEL_LOAD_BASE
        ld      (RESET_VECTOR + 1), hl
        ld      a, 0xC3
        ld      (SYSCALL_VECTOR), a
        ld      hl, KERNEL_SYSCALL_GATE
        ld      (SYSCALL_VECTOR + 1), hl
        ld      a, 0xED
        ld      (IM1_VECTOR), a
        ld      (NMI_VECTOR), a
        ld      a, 0x4D
        ld      (IM1_VECTOR + 1), a
        ld      a, 0x45
        ld      (NMI_VECTOR + 1), a
        ld      hl, (OS_ENTRY_ADDRESS)
        jp      (hl)
rom_trampoline_end:

        include "serial.asm"
        include "cf.asm"

msg_banner:
        defb    13, 10
        defm    "Z80 OS V1 ROM STAGE 3"
        defb    13, 10
        defm    "clock=7.3728MHz serial=115200 8N1 CF=read-only"
        defb    13, 10, 0
msg_ram_ok:
        defm    "RAM 4000/8000/C000 PASS"
        defb    13, 10, 0
msg_cf_ok:
        defm    "CF reset + 8-bit PIO PASS"
        defb    13, 10, 0
msg_mbr_ok:
        defm    "MBR signature PASS"
        defb    13, 10, 0
msg_partition:
        defm    "FAT16 primary="
        defb    0
msg_type:
        defm    " type="
        defb    0
msg_lba:
        defm    " start_LBA="
        defb    0
msg_sectors:
        defm    " sectors="
        defb    0
msg_bpb_ok:
        defm    "VBR/BPB PASS"
        defb    13, 10, 0
msg_bps:
        defm    "bps="
        defb    0
msg_spc:
        defm    " spc="
        defb    0
msg_reserved:
        defm    " reserved="
        defb    0
msg_fats:
        defm    " fats="
        defb    0
msg_root:
        defm    " root_entries="
        defb    0
msg_spf:
        defm    " sectors/FAT="
        defb    0
msg_first_fat:
        defm    "first_FAT_LBA="
        defb    0
msg_root_lba:
        defm    " root_LBA="
        defb    0
msg_root_sectors:
        defm    " root_sectors="
        defb    0
msg_data_lba:
        defm    " data_LBA="
        defb    0
msg_os_found:
        defm    "OS.BIN FOUND first_cluster="
        defb    0
msg_os_size:
        defm    " size="
        defb    0
msg_os_header_ok:
        defm    "OS.BIN LOAD+HEADER PASS payload="
        defb    0
msg_os_crc:
        defm    " CRC16="
        defb    0
msg_disable_rom:
        defm    "RAM trampoline PASS; disabling ROM and jumping to D000"
        defb    13, 10, 0
msg_fail:
        defm    "BOOT FAIL code="
        defb    0
msg_status:
        defm    " CF_status="
        defb    0
msg_error:
        defm    " CF_error="
        defb    0

os_short_name:
        defm    "OS      BIN"

        defs    ROM_SIZE - $, 0xFF
