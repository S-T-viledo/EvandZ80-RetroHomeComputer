; On-disk formats frozen for Z80 OS V1.

SECTOR_SIZE             equ 512
SECTOR_SIGNATURE_OFF    equ 510
SECTOR_SIGNATURE_0      equ 0x55
SECTOR_SIGNATURE_1      equ 0xAA

; PC/MBR primary partition table.
MBR_PARTITION_TABLE_OFF equ 0x01BE
MBR_PARTITION_SIZE      equ 16
MBR_PRIMARY_COUNT       equ 4
MBR_PART_BOOT_OFF       equ 0
MBR_PART_TYPE_OFF       equ 4
MBR_PART_LBA_OFF        equ 8
MBR_PART_SECTORS_OFF    equ 12
PART_TYPE_FAT16_SMALL   equ 0x04
PART_TYPE_FAT16         equ 0x06
PART_TYPE_FAT16_LBA     equ 0x0E

; FAT12/16 BIOS Parameter Block offsets within the volume boot sector.
BPB_BYTES_PER_SECTOR    equ 11
BPB_SECTORS_PER_CLUSTER equ 13
BPB_RESERVED_SECTORS    equ 14
BPB_FAT_COUNT           equ 16
BPB_ROOT_ENTRY_COUNT    equ 17
BPB_TOTAL_SECTORS_16    equ 19
BPB_SECTORS_PER_FAT_16  equ 22
BPB_TOTAL_SECTORS_32    equ 32

; OS.BIN file header (16 bytes, followed immediately by the payload).
; 00..03 magic "Z8OS"; 04 version; 05 header size; 06..07 flags/reserved;
; 08..09 payload size; 0A..0B BSS size; 0C..0D entry offset;
; 0E..0F CRC-16/CCITT-FALSE of payload.
OS_MAGIC_0              equ 'Z'
OS_MAGIC_1              equ '8'
OS_MAGIC_2              equ 'O'
OS_MAGIC_3              equ 'S'
BIN_OFF_VERSION         equ 4
BIN_OFF_HEADER_SIZE     equ 5
BIN_OFF_FLAGS           equ 6
BIN_OFF_PAYLOAD_SIZE    equ 8
BIN_OFF_BSS_SIZE        equ 10
BIN_OFF_ENTRY_OFFSET    equ 12
BIN_OFF_CRC16           equ 14

; Application header uses the same layout with magic "Z8AP".
APP_MAGIC_0             equ 'Z'
APP_MAGIC_1             equ '8'
APP_MAGIC_2             equ 'A'
APP_MAGIC_3             equ 'P'

