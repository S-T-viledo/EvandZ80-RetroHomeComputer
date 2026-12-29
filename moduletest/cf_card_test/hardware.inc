; Final_board2_2 CF task-file ports and SIO A.
SIO_A_DATA      equ 0x00
SIO_A_CTRL      equ 0x01
SIO_B_CTRL      equ 0x03

CF_DATA         equ 0x10
CF_ERROR        equ 0x11
CF_FEATURES     equ 0x11
CF_SECCOUNT     equ 0x12
CF_LBA0         equ 0x13
CF_LBA1         equ 0x14
CF_LBA2         equ 0x15
CF_DRIVE_HEAD   equ 0x16
CF_STATUS       equ 0x17
CF_COMMAND      equ 0x17
CF_ALT_STATUS   equ 0x1E
CF_DEV_CONTROL  equ 0x1E

ATA_BSY         equ 0x80
ATA_DRDY        equ 0x40
ATA_DF          equ 0x20
ATA_DRQ         equ 0x08
ATA_ERR         equ 0x01

CMD_READ        equ 0x20
CMD_WRITE       equ 0x30
CMD_IDENTIFY    equ 0xEC
CMD_SET_FEATURE equ 0xEF

; CF-to-IDE adapter jumper: E0h=Device 0/Master, F0h=Device 1/Slave.
CF_DRIVE_BASE   equ 0xE0

SECTOR_BUFFER   equ 0xE000
BACKUP_BUFFER   equ 0xE200
STACK_TOP       equ 0xFDF0
RR0_TX_EMPTY    equ 0x04
RR0_RX_AVAIL    equ 0x01

; Dedicated destructive-test LBA.  Change this only for a blank/backed-up CF.
TEST_LBA_0      equ 0x00
TEST_LBA_1      equ 0x10
TEST_LBA_2      equ 0x00
TEST_LBA_3      equ 0x00
