; Final_board2_1 hardware definitions used by the ROM-disable test.
SIO_A_DATA      equ 0x00
SIO_A_CTRL      equ 0x01
SIO_B_CTRL      equ 0x03

BOOT_CTRL_PORT  equ 0xF0      ; any C0h-FFh normal OUT with D0=1 disables ROM
STACK_TOP       equ 0xFDF0
RAM_ENTRY       equ 0xC000
RESET_MARKER    equ 0xFBF0

RR0_TX_EMPTY    equ 0x04

