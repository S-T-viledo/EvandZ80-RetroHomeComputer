; Final Z80 board: 3.6864 MHz system/SIO clock, terminal 57600 8N1.
SIO_A_DATA      equ 0x00
SIO_A_CTRL      equ 0x01
SIO_B_CTRL      equ 0x03

PIO_B_DATA      equ 0x06
PIO_B_CTRL      equ 0x07

CF_DATA         equ 0x10
CF_ERROR        equ 0x11
CF_FEATURES     equ 0x11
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

CMD_IDENTIFY    equ 0xEC
CMD_SET_FEATURE equ 0xEF
CF_DRIVE_BASE   equ 0xE0

; PIO B bit 4 receives the active-low signal after the 2N7002 inverter.
CF_IRQ_BIT      equ 4
CF_IRQ_MASK     equ 0x10
PIO_VECTOR      equ 0x60

IM2_PAGE        equ 0xFE
IM2_TABLE       equ 0xFE00
STACK_TOP       equ 0xFDF0
IDENTIFY_BUFFER equ 0xE000

IRQ_FLAG        equ 0xFC00
IRQ_COUNT       equ 0xFC01
ISR_PIO_B       equ 0xFC02
ISR_STATUS      equ 0xFC03

RR0_TX_EMPTY    equ 0x04
TEST_CYCLES     equ 0x20       ; 32 non-destructive IDENTIFY interrupts

