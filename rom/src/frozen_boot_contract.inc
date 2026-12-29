;==============================================================================
; Z80 OS V1 FROZEN BOOT ROM CONTRACT
;
; This private snapshot intentionally decouples the programmed Boot ROM from
; common headers that may evolve with the RAM kernel. Do not change values in
; this file after the 115200 Boot ROM has passed its one-time hardware test.
;==============================================================================

SYSTEM_CLOCK_HZ         equ 7372800
CONSOLE_BAUD            equ 115200

SIO_A_DATA              equ 0x00
SIO_A_CTRL              equ 0x01
SIO_B_DATA              equ 0x02
SIO_B_CTRL              equ 0x03
SIO_RR0_RX_AVAIL        equ 0x01
SIO_RR0_TX_EMPTY        equ 0x04
SIO_WR4_CONSOLE_8N1    equ 0xC4       ; 7.3728 MHz /64 = 115200 (field-proven /64 encoding)

CF_DATA                 equ 0x10
CF_ERROR                equ 0x11
CF_FEATURES             equ 0x11
CF_SECCOUNT             equ 0x12
CF_LBA0                 equ 0x13
CF_LBA1                 equ 0x14
CF_LBA2                 equ 0x15
CF_DRIVE_HEAD           equ 0x16
CF_STATUS               equ 0x17
CF_COMMAND              equ 0x17
CF_ALT_STATUS           equ 0x1E
CF_DEV_CONTROL          equ 0x1E
ATA_BSY                 equ 0x80
ATA_DRDY                equ 0x40
ATA_DF                  equ 0x20
ATA_DRQ                 equ 0x08
ATA_ERR                 equ 0x01
ATA_CMD_READ_SECTORS    equ 0x20
ATA_CMD_WRITE_SECTORS   equ 0x30
ATA_CMD_IDENTIFY        equ 0xEC
ATA_CMD_SET_FEATURES    equ 0xEF
ATA_FEATURE_8BIT        equ 0x01
ATA_DEV_CONTROL_SRST    equ 0x04
CF_DRIVE_BASE           equ 0xE0

ROM_SIZE                equ 0x4000
ROM_DISABLE_PORT        equ 0xF0
ROM_DISABLE_VALUE       equ 0x01

LOW_VECTOR_BASE         equ 0x0000
LOW_VECTOR_END          equ 0x0100
SHELL_ENTRY             equ 0x0100
KERNEL_BASE             equ 0xD000
KERNEL_SYSCALL_GATE     equ 0xD008
RESET_VECTOR            equ 0x0000
SYSCALL_VECTOR          equ 0x0008
IM1_VECTOR              equ 0x0038
NMI_VECTOR              equ 0x0066
BIN_HEADER_SIZE         equ 16
BIN_FORMAT_VERSION      equ 1

ERR_OK                  equ 0x00
ERR_CF_TIMEOUT          equ 0x01
ERR_CF_STATUS           equ 0x02
ERR_MBR_SIGNATURE       equ 0x03
ERR_MBR_NO_FAT16        equ 0x04
ERR_VBR_SIGNATURE       equ 0x05
ERR_BPB_SECTOR_SIZE     equ 0x06
ERR_BPB_CLUSTER_SIZE    equ 0x07
ERR_BPB_RESERVED        equ 0x08
ERR_BPB_FAT_COUNT       equ 0x09
ERR_BPB_ROOT_ENTRIES    equ 0x0A
ERR_BPB_FAT_SIZE        equ 0x0B
ERR_BPB_TOTAL_SECTORS   equ 0x0C
ERR_RAM_TEST            equ 0x0D
ERR_OS_NOT_FOUND        equ 0x0E
ERR_OS_BAD_ENTRY        equ 0x0F
ERR_OS_HEADER           equ 0x10
ERR_OS_FILE_SIZE        equ 0x11
ERR_OS_LOAD_RANGE       equ 0x12
ERR_OS_FAT_CHAIN        equ 0x13
ERR_OS_CRC              equ 0x14
ERR_ROM_TRAMPOLINE      equ 0x15

SECTOR_SIZE             equ 512
SECTOR_SIGNATURE_OFF    equ 510
SECTOR_SIGNATURE_0      equ 0x55
SECTOR_SIGNATURE_1      equ 0xAA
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

BPB_BYTES_PER_SECTOR    equ 11
BPB_SECTORS_PER_CLUSTER equ 13
BPB_RESERVED_SECTORS    equ 14
BPB_FAT_COUNT           equ 16
BPB_ROOT_ENTRY_COUNT    equ 17
BPB_TOTAL_SECTORS_16    equ 19
BPB_SECTORS_PER_FAT_16  equ 22
BPB_TOTAL_SECTORS_32    equ 32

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

