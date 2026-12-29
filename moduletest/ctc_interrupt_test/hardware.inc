;==============================================================================
; Final_board2_1 / Final_board2_2 hardware constants
;
; Sources:
;   doc/SCH_Schematic5_1_2026-08-05.pdf
;   doc/SCH_Schematic6_2026-08-05.pdf
;   doc/Z80 final-board short-term test plan
;==============================================================================

; I/O map decoded by GAL_IO.
SIO_A_DATA      equ 0x00
SIO_A_CTRL      equ 0x01
SIO_B_DATA      equ 0x02
SIO_B_CTRL      equ 0x03

PIO_A_DATA      equ 0x04
PIO_A_CTRL      equ 0x05
PIO_B_DATA      equ 0x06
PIO_B_CTRL      equ 0x07

CTC_CH0         equ 0x08
CTC_CH1         equ 0x09
CTC_CH2         equ 0x0A
CTC_CH3         equ 0x0B

; IM 2 vectors.  All are even because the CPU fetches a little-endian
; service-routine address from (I:vector) and (I:vector+1).
CTC_VECTOR      equ 0x40        ; CTC supplies 40h,42h,44h,46h for CH0..CH3
SIO_VECTOR      equ 0x50        ; Fixed SIO vector; Status Affects Vector = 0

; RAM layout.  The board maps RAM at 4000h-FFFFh before ROM disable.
IM2_PAGE        equ 0xFE
IM2_TABLE       equ 0xFE00
STACK_TOP       equ 0xFDF0

; SIO RR0 bits.
RR0_RX_AVAIL    equ 0x01
RR0_TX_EMPTY    equ 0x04

; CTC control words.
; A7h = interrupt on, timer mode, /256 prescaler, rising edge selection,
;       automatic trigger, time constant follows, software reset, control.
CTC_TIMER_INT   equ 0xA7
; D7h = interrupt on, counter mode, rising CLK/TRG edge, time constant
;       follows, software reset, control word.  With TC=1 this interrupts on
;       every rising edge at TRG2.  The HCT14 makes this correspond to the
;       original PS/2 keyboard clock's falling (data-valid) edge.
CTC_COUNTER_INT_RISING equ 0xD7
CTC_RESET       equ 0x03

; Clock-specific build values.  build_all.bat produces both configurations.
; SIO remains in x64 mode, so baud = system clock / 64.
IFDEF CLOCK_36864
CTC_TIME_CONSTANT equ 144        ; 3686400 / (256 * 144) = 100 Hz
SIO_BAUD_VALUE     equ 57600
PRIORITY_DELAY_OUTER equ 6       ; ~same user trigger window as 1.8432 MHz
ELSE
CTC_TIME_CONSTANT equ 72         ; 1843200 / (256 * 72) = 100 Hz
SIO_BAUD_VALUE     equ 28800
PRIORITY_DELAY_OUTER equ 3
ENDIF
