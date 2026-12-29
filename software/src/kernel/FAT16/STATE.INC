; FAT16 runtime layout. Code must remain below FB00h.

FS_SECTOR_BUFFER        equ 0xFB00     ; 512 bytes

FS_MOUNTED              equ 0xFF20
FS_SECTORS_PER_CLUSTER  equ 0xFF21
FS_FIRST_FAT_LBA        equ 0xFF22     ; dword
FS_ROOT_DIR_LBA         equ 0xFF26     ; dword
FS_DATA_AREA_LBA        equ 0xFF2A     ; dword
FS_ROOT_DIR_SECTORS     equ 0xFF2E     ; word

FS_FILE_OPEN            equ 0xFF30
FS_FILE_CLUSTER         equ 0xFF31     ; word
FS_FILE_SECTOR_INDEX    equ 0xFF33
FS_FILE_BUFFER_VALID    equ 0xFF34
FS_FILE_BUFFER_OFFSET   equ 0xFF35     ; word, 0..512
FS_FILE_REMAINING       equ 0xFF37     ; dword
FS_FILE_SIZE            equ 0xFF3B     ; dword
FS_FILE_READ_COUNT      equ 0xFF3F     ; word

FS_DIR_OPEN             equ 0xFF50
FS_DIR_ROOT             equ 0xFF51
FS_DIR_CLUSTER          equ 0xFF52     ; word
FS_DIR_LBA              equ 0xFF54     ; dword
FS_DIR_SECTORS_LEFT     equ 0xFF58     ; word
FS_DIR_ENTRY_INDEX      equ 0xFF5A
FS_DIR_BUFFER_VALID     equ 0xFF5B

FS_PATH_PTR             equ 0xFF60     ; word
FS_PATH_CLUSTER         equ 0xFF62     ; word
FS_PATH_HAS_MORE        equ 0xFF64
FS_NAME_83              equ 0xFF65     ; 11 bytes
FS_ENTRY_BUFFER         equ 0xFF70     ; 32 bytes

FS_FAT_LOOKUP_LBA       equ 0xFF90     ; dword
FS_FAT_ENTRY_OFFSET     equ 0xFF94     ; word
FS_TEMP_LBA             equ 0xFF96     ; dword
FS_CF_STATUS            equ 0xFF9A
FS_CF_ERROR             equ 0xFF9B
FS_RESULT               equ 0xFF9C
FS_FIND_NAME_PTR        equ 0xFF9D     ; word
FS_IO_DEST              equ 0xFFA0     ; word
FS_IO_REQUEST           equ 0xFFA2     ; word
FS_SHELL_DEST           equ 0xFFA4     ; word
FS_FAT_COUNT            equ 0xFFA6
FS_SECTORS_PER_FAT      equ 0xFFA7     ; word
FS_SECOND_FAT_LBA       equ 0xFFA9     ; dword
FS_ALLOC_HINT           equ 0xFFAD     ; word
FS_FAT_TARGET_CLUSTER   equ 0xFFAF     ; word
FS_FAT_TARGET_VALUE     equ 0xFFB1     ; word

FS_WRITE_OPEN           equ 0xFFB3
FS_WRITE_FIRST_CLUSTER  equ 0xFFB4     ; word
FS_WRITE_CURRENT_CLUSTER equ 0xFFB6    ; word, last cluster linked into chain
FS_WRITE_PENDING_CLUSTER equ 0xFFB8    ; word, data written before it is linked
FS_WRITE_SECTOR_INDEX   equ 0xFFBA
FS_WRITE_BUFFER_OFFSET  equ 0xFFBB     ; word, 0..512
FS_WRITE_SIZE           equ 0xFFBD     ; dword
FS_WRITE_SLOT_LBA       equ 0xFFC1     ; dword
FS_WRITE_SLOT_OFFSET    equ 0xFFC5     ; word
FS_WRITE_PARENT         equ 0xFFC7     ; word
FS_WRITE_NAME           equ 0xFFC9     ; 11 bytes
FS_WRITE_NEEDS_CLUSTER  equ 0xFFD4

FS_MUT_SLOT_LBA         equ 0xFFD5     ; dword
FS_MUT_SLOT_OFFSET      equ 0xFFD9     ; word
FS_MUT_CLUSTER          equ 0xFFDB     ; word
FS_MUT_PARENT           equ 0xFFDD     ; word
FS_MUT_NAME             equ 0xFFDF     ; 11 bytes

FS_LAST_ENTRY_LBA       equ 0xFFEA     ; dword
FS_LAST_ENTRY_OFFSET    equ 0xFFEE     ; word
FS_MAX_CLUSTER          equ 0xFFF0     ; exclusive FAT entry limit
FS_IO_PHASE             equ 0xFFF2
FS_FLUSH_SUPPORTED      equ 0xFFF3
FS_VERIFY_INDEX         equ 0xFFF4
FS_VERIFY_EXPECTED      equ 0xFFF5
FS_VERIFY_ACTUAL        equ 0xFFF6
FS_DIAG_FAILURE         equ 0xFFF7


; Workspace interface required by common/cf_pio.asm.
SECTOR_BUFFER           equ FS_SECTOR_BUFFER
CF_LAST_STATUS          equ FS_CF_STATUS
CF_LAST_ERROR           equ FS_CF_ERROR
CF_IO_RESULT            equ FS_RESULT
CF_FLUSH_SUPPORTED      equ FS_FLUSH_SUPPORTED

; Frozen ROM handoff fields copied during fat16_init.
BOOT_FS_SPC             equ kernel_boot_handoff + 13
BOOT_PARTITION_LBA      equ kernel_boot_handoff
BOOT_FIRST_FAT_LBA      equ kernel_boot_handoff + 16
BOOT_ROOT_DIR_LBA       equ kernel_boot_handoff + 20
BOOT_DATA_AREA_LBA      equ kernel_boot_handoff + 28
BOOT_ROOT_DIR_SECTORS   equ kernel_boot_handoff + 32
