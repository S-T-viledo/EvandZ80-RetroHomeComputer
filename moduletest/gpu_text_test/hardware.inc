; Board constants are shared with the current RAM OS, not the frozen ROM.
        include "../../z80-os/common/hw.inc"
        include "../../z80-os/common/abi.inc"

GPU_COMMAND             equ 0x40
GPU_STATUS              equ 0x40
GPU_DATA                equ 0x41
GPU_PENDING             equ 0x41
GPU_CHARACTER           equ 0x42
GPU_COLUMN              equ 0x42
GPU_ROW                 equ 0x43

GPU_CMD_CANCEL          equ 0x00
GPU_CMD_CLEAR           equ 0x01
GPU_CMD_CURSOR          equ 0x02
GPU_CMD_FG              equ 0x03
GPU_CMD_BG              equ 0x04
GPU_CMD_ATTR            equ 0x05
GPU_CMD_CHAR            equ 0x06
GPU_CMD_STRING          equ 0x07

GPU_COLUMNS             equ 80
GPU_ROWS                equ 30
GPU_ATTR_NORMAL         equ 0
GPU_ATTR_BOLD           equ 1
; Bounded polling, independent of interrupts. At 3.6864 MHz this allows
; over one second for FPGA startup. No per-character software delay is needed.
GPU_POLL_LIMIT          equ 0xFFFF

GPU_ERR_INTERFACE       equ 0xE1       ; no valid signature / reserved bits set
GPU_ERR_TIMEOUT         equ 0xE2       ; valid interface did not become ready
GPU_ERR_STICKY          equ 0xE3
GPU_ERR_PENDING         equ 0xE4
GPU_ERR_READBACK        equ 0xE5
