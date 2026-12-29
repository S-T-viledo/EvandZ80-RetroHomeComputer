; Z80 final mainboard hardware contract.
; Keep hardware addresses and clock-derived constants in this file only.

SYSTEM_CLOCK_HZ         equ 7372800     ; 2026-09-30 crystal upgrade, 2x the original 3.6864 MHz

; Z80 SIO/2
SIO_A_DATA              equ 0x00
SIO_A_CTRL              equ 0x01
SIO_B_DATA              equ 0x02
SIO_B_CTRL              equ 0x03
SIO_RR0_RX_AVAIL        equ 0x01
SIO_RR0_TX_EMPTY        equ 0x04

; Z80 PIO
PIO_A_DATA              equ 0x04
PIO_A_CTRL              equ 0x05
PIO_B_DATA              equ 0x06
PIO_B_CTRL              equ 0x07

; Z80 CTC
CTC_CH0                 equ 0x08
CTC_CH1                 equ 0x09
CTC_CH2                 equ 0x0A
CTC_CH3                 equ 0x0B

; CompactFlash task-file, 8-bit PIO mode.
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

; Tang Nano 20K text GPU in the first physical expansion slot (SLOT0).
; The current FPGA protocol decodes only A1:A0 inside the 40h-4Fh window.
GPU_COMMAND             equ 0x40
GPU_STATUS              equ 0x40
GPU_DATA                equ 0x41
GPU_PENDING             equ 0x41
GPU_CHARACTER           equ 0x42
GPU_COLUMN              equ 0x42
GPU_ROW                 equ 0x43

GPU_STATUS_SIGNATURE    equ 0x80
GPU_STATUS_ERROR        equ 0x40
GPU_STATUS_PENDING      equ 0x04
GPU_STATUS_BUSY         equ 0x02
GPU_STATUS_READY        equ 0x01

GPU_CMD_CANCEL          equ 0x00
GPU_CMD_CLEAR           equ 0x01
GPU_CMD_SET_CURSOR      equ 0x02
GPU_CMD_SET_FG          equ 0x03
GPU_CMD_SET_BG          equ 0x04
GPU_CMD_SET_ATTR        equ 0x05
GPU_CMD_WRITE_CHAR      equ 0x06
GPU_CMD_WRITE_STRING    equ 0x07
; Stage 17: scroll the text screen up one row (rows 1..29 -> 0..28, clear
; row 29 with the current colours). No parameters. Poll status busy until
; the scroll engine finishes.
GPU_CMD_SCROLL          equ 0x08

; Stage 8 mode register (44h). Write: bit0 = graphics request (refused with
; GPU_STATUS_ERROR until the framebuffer reports fb_ready); bits 7:1 must be
; zero. Read: bit0 = mode_active, bit1 = mode_pending (latched, not yet
; applied -- the FPGA applies requests at frame start, so a switch is
; frame-atomic).
GPU_MODE_REG            equ 0x44
GPU_MODE_GRAPHICS       equ 0x01
GPU_MODE_TEXT           equ 0x00
GPU_MODE_RD_ACTIVE      equ 0x01
GPU_MODE_RD_PENDING     equ 0x02

; Stage 9 display-page register (45h).  Write: bit0 = requested page (0 = A
; at SDRAM 0x000000, 1 = B at 0x080000); bits 7:1 must be zero.  Read:
; bit0 = active page, bit1 = pending (latched, applied at the next frame
; boundary -- same frame-atomic contract as the mode register).
GPU_PAGE_REG            equ 0x45
GPU_PAGE_B              equ 0x01
GPU_PAGE_A              equ 0x00
GPU_PAGE_RD_ACTIVE      equ 0x01
GPU_PAGE_RD_PENDING     equ 0x02

; Stage 10 command FIFO.  A command is a 40-bit FIFO word split as
; {opcode[7:0], len_words[7:0], payload[23:0]}: len_words counts ADDITIONAL
; 5-byte words that follow (each payload word is padded with zeros to 5
; bytes), so a len-0 command is exactly 5 port writes.  The Z80 streams the
; bytes through 46h; the driver must reserve ring space first (see 46h/47h
; reads) -- the packer drops a word and latches FIFO_ERROR rather than
; overwrite, so space discipline is mandatory, not optional.
;
;   46h OUT  push one command-stream byte
;   46h IN   free words [7:0]  (free = 512 - words stored; never 0 in
;            normal operation: the packer gates at 511 stored words, and
;            after a flush the ring reads exactly 512 free)
;   47h OUT  control: bit0 = flush (realigns ring + packer; no pushes
;            between flush and flush_ack), bit1 = clear sticky errors
;   47h IN   {bit0 VBLANK, bit1 CMD_DONE (ring empty && consumer idle),
;            bit2 FIFO_ERROR (sticky: overflow / unknown opcode), bit3
;            FLUSH_ACK, bit4 free words [8], bits7:5 packer byte phase
;            0-4}
;   48h-4Ah  last retired TAG payload bytes 0/1/2 (stable once CMD_DONE)
;   4Bh/4Ch  retired command count lo/hi (16-bit, stable once CMD_DONE)
;
; Driver contract: reads of 48h-4Ch are only meaningful once CMD_DONE is
; observed (consumer idle => counters static => coherent across domains).
GPU_CMDDATA_REG         equ 0x46
GPU_CMDCTL_REG          equ 0x47
GPU_CMDCTL_FLUSH        equ 0x01
GPU_CMDCTL_CLRERR       equ 0x02
GPU_STATC_VBLANK        equ 0x01
GPU_STATC_CMD_DONE      equ 0x02
GPU_STATC_FIFO_ERROR    equ 0x04
GPU_STATC_FREE_HI       equ 0x10
GPU_STATC_FLUSH_ACK     equ 0x08
GPU_STATC_PHASE_MASK    equ 0xE0
GPU_TAG_REG0            equ 0x48
GPU_TAG_REG1            equ 0x49
GPU_TAG_REG2            equ 0x4A
GPU_RETIRED_REG0        equ 0x4B
GPU_RETIRED_REG1        equ 0x4C
; Stage 13 hardware cursor (32x32, RGB332, color key 0x00 = transparent).
; The WRITE path of 48h-4Fh (the read decode is separate: 48h-4Ch still
; return tag/retired bytes).  Position and enable are REQUEST registers:
; they latch at the next frame boundary, so a move is whole-frame atomic.
; Image RAM takes effect immediately -- upload before enabling; a rewrite
; while displayed can tear one frame at most.
;
;   48h W  X[7:0]
;   49h W  X[9:8] in bits 1:0 (bits 7:2 must be 0 -> error flag)
;   4Ah W  Y[7:0]
;   4Bh W  Y[8]   in bit 0     (bits 7:1 must be 0 -> error flag)
;   4Dh W  bit0 = enable request (bits 7:1 must be 0 -> error flag)
;   4Eh W  image byte at the auto-increment pointer (row-major, addr =
;          y*32 + x, byte 0 = image top-left; 1024 bytes per image)
;   4Fh W  any write resets the upload pointer to 0
;   4Dh R  upload pointer[7:0]
;   4Eh R  {4'b0, enable_active, pointer[9:8]} -- after exactly 1024 DATA
;          writes the pointer has wrapped back to 0 (upload check)
GPU_CURSOR_X_LO          equ 0x48
GPU_CURSOR_X_HI          equ 0x49
GPU_CURSOR_Y_LO          equ 0x4A
GPU_CURSOR_Y_HI          equ 0x4B
GPU_CURSOR_CTL           equ 0x4D
GPU_CURSOR_DATA          equ 0x4E
GPU_CURSOR_PTR           equ 0x4F
GPU_CURSOR_ENABLE        equ 0x01
; Command opcodes (Stage 10 test set; Stage 11 extends upward).
GPU_OP_NOP              equ 0x00
GPU_OP_TAG              equ 0x01
GPU_OP_BULK             equ 0x02

; Stage 11 draw opcodes (executed by blit_engine; dispatch contract frozen
; across rtl/gfx_command_fifo.v <-> rtl/blit_engine.v <-> this file <->
; tests/probe_gblit.py).  Params are little-endian byte streams pushed
; through 46h right after the {opcode,len,payload} header: the header
; payload carries param bytes 0..2, each additional 5-byte FIFO word carries
; 5 more (first-pushed byte = word bit 39:32).  Word alignment: len_words
; must be ceil((params-3)/5); leftover byte slots are zero pad.  Draw
; commands always target the HIDDEN page; geometry violations latch the
; sticky FIFO_ERROR (47h bit2) and draw nothing.  The 47h bit1 edge also
; clears engine errors.
;
; GPU_OP_CLEAR 03, len 0, payload[23:16] = color: fill the whole hidden
;   page (~10 ms, engine-paced).
; GPU_OP_FILL 04, len 2, 9 params + 1 pad:
;   x u16le, y u16le, w u16le, h u16le, color u8.  Stage 16: x/w take any
;   integer (edge words masked by DQM); w,h!=0, x+w<=640, y+h<=480.
; GPU_OP_LINE 05, len 2, 9 params + 1 pad:
;   x0,y0,x1,y1 u16le, color u8.  Bresenham, inclusive endpoints,
;   x<=639, y<=479.
; GPU_OP_BLIT 06, len 2, 11 params + 2 pad:
;   dx,dy,w,h u16le, src_off u24le.  Opaque copy from the staging region
;   (0x100000 window, src_off is its 20-bit offset).  Staging rows are
;   flat-packed w*h bytes at src_off (row r = src_off + r*w .. +w-1);
;   pixel j of row r lands at (dx+j, dy+r).  Stage G14: dx and w take any
;   integer -- no 4-alignment (the engine over-reads the staging row by at
;   most 3 bytes past its end; those lanes are masked off).  Bounds as
;   FILL (w,h != 0, dx+w <= 640, dy+h <= 480) plus src_off[23:20] == 0 and
;   src_off % 4 == 0; driver must keep src_off + w*h <= 0xFFFFF.
; GPU_OP_BLIT_T 07, len 2, 12 params + 1 pad:
;   BLIT params + key u8.  Lanes whose source byte == key are skipped (the
;   destination pixel survives); a fully transparent word writes nothing.
; GPU_OP_STREAM 08, len N, payload[23:0] = dst_off u24le, then N words of
;   pixel bytes (4 pixels + 1 zero pad byte each, first-pushed pixel =
;   lowest byte address) written into the staging region at dst_off.
;   dst_off%4==0 and dst_off + 4*N <= 0xFFFFF.
; GPU_OP_CHAR 09 (Stage 12), len 1, 6 params: x u16le, y u16le, char u8,
;   color u8.  Draws one 8x16 console glyph into the hidden page at (x,y).
;   x%4==0, x<=632, y<=464; non-printable codes (outside 0x20-0x7E and
;   0xB0-0xDF) draw nothing.  Transparent background: only set font bits
;   write (destination pixels under clear bits survive).
; GPU_OP_TEXT 0A (Stage 12), len = 1 + (count+4)/5, 7 params then count
;   chars streamed 5 per word (zero padded):
;   x u16le, y u16le, color u8, count u8, then count char bytes.
;   Draws count glyphs left to right, 8px advance, x+8*count<=640.
;   count=0 draws nothing (legal no-op).  Same alignment/transparency/
;   printable rules as CHAR.
GPU_OP_CLEAR            equ 0x03
GPU_OP_FILL             equ 0x04
GPU_OP_LINE             equ 0x05
GPU_OP_BLIT             equ 0x06
GPU_OP_BLIT_T           equ 0x07
GPU_OP_STREAM           equ 0x08
GPU_OP_CHAR             equ 0x09
GPU_OP_TEXT             equ 0x0A
; CJK_CHAR (Stage CJK): draw one 16x16 GB2312 glyph from the SDRAM font.
; len 1, 7 params: x u16le, y u16le, idx u16le, color u8 (+1 pad byte).
;   x%4==0, x<=624, y<=464; idx = (qu-1)*94 + (wei-1) in 0..8835, i.e. the
;   offset into the GB2312 94x94 grid.  Font lives at SDRAM byte 0x200000,
;   32 bytes/glyph (16 rows x 2 bytes big-endian, bit15 = leftmost).  Set
;   bits paint color, clear bits are transparent (DQM lane mask, no RMW).
;   The driver streams the whole font in with GPU_OP_FONT_LOAD at boot.
GPU_OP_CJK              equ 0x0E
; CJK_TEXT (Stage CJK): draw a run of 16x16 GB2312 glyphs, 16px advance.
; len_words = count (or 1 when count=0); params: x u16le, y u16le, color u8,
;   count u8, then count 16-bit grid indices.  Layout: header word carries
;   x_lo,x_hi,y_lo; word1 = y_hi,color,count,idx0_lo,idx0_hi; each following
;   word = idxN_lo,idxN_hi,0,0,0 (one index per word).  x%4==0, x+16*count<=640,
;   y<=464.  Same SDRAM font / transparency as GPU_OP_CJK.
GPU_OP_CJK_TEXT         equ 0x10
; FONT_LOAD (Stage CJK): stream font bytes into the SDRAM font region.
; len N, header payload = 24-bit dst byte offset (relative to 0x200000),
; then N words of 4 bytes (first-pushed byte = lowest address), exactly like
; STREAM but targeting the font region.  dst%4==0, dst + 4*N <= font size.
GPU_OP_FONT_LOAD        equ 0x0F
GPU_FONT_BASE           equ 0x200000
GPU_FONT_BYTES          equ 282752       ; 94*94*32
; Stage 18: framebuffer region copy with clipping (source = framebuffer page).
; len 2, 13 params: dx,dy,w,h u16le, sx,sy u16le, flags u8
;   (flags bit0: 0 = source HIDDEN page, 1 = source VISIBLE page).
; Pixels are copied forward; both source and dest are clipped to the screen
; (w' = min(w,640-dx,640-sx), h' = min(h,480-dy,480-sy)).   Overlapping
; copy on the same page is not guaranteed (use different pages for scroll).
GPU_OP_COPYFB           equ 0x0B
; Stage 19: alpha-blended fill.  len 2, 10 params:
;   x,y,w,h u16le, color u8 (RGB332), alpha u8 (0=dest .. 255=color).
; Reads the destination word, blends per byte lane (out = (dst*(256-a)+
; color*a)>>8), writes back with edge-lane masks.  Same bounds as FILL.
GPU_OP_AFILL            equ 0x0C
; Stage 20: rectangle outline (1px border).  len 2, 9 params + pad:
;   x,y,w,h u16le, color u8.  w,h != 0, x+w<=640, y+h<=480.
GPU_OP_RECT             equ 0x0D
; GPU3D stage 0: low-resolution 160-column ray spans.  RAY_COLUMN carries
; column/top/bottom/color/depth/flags plus two pad bytes; RAY_CLEAR has a
; zero-length payload and therefore three zero header-payload bytes.
GPU_OP_RAY_COLUMN       equ 0x20
GPU_OP_RAY_CLEAR        equ 0x24
; Stage 22: 320x240 ray column (2x2 expansion into the 640x480 page).
;   len 1, params: col u16le, top u8, bottom u8, color u8, depth u8, flags u8
;   + 1 pad.  col 0..319, top/bottom 0..239, depth != 0.  Depth buffer is
;   320 entries; RAY_CLEAR (24h) resets all 320.  Nearest depth wins.
GPU_OP_RAY2             equ 0x21
; HDMI voxel extension. Write all 2048 cells before the first frame.
GPU_OP_VOXSET           equ 0x25  ; len 0: y:x nibbles, z (0..7), material (0..7)
GPU_OP_VOX              equ 0x26  ; len 2: x,y U8.8 LE, z U4.4, then signed Q6
                                 ; forward xyz, right xy, up xyz (8 bytes)


GPU_COLUMNS             equ 80
GPU_ROWS                equ 30
GPU_ATTR_NORMAL         equ 0
GPU_ATTR_BOLD           equ 1

ATA_BSY                 equ 0x80
ATA_DRDY                equ 0x40
ATA_DF                  equ 0x20
ATA_DRQ                 equ 0x08
ATA_ERR                 equ 0x01

ATA_CMD_READ_SECTORS    equ 0x20
ATA_CMD_WRITE_SECTORS   equ 0x30
ATA_CMD_FLUSH_CACHE     equ 0xE7
ATA_CMD_IDENTIFY        equ 0xEC
ATA_CMD_SET_FEATURES    equ 0xEF
ATA_FEATURE_8BIT        equ 0x01
ATA_DEV_CONTROL_SRST    equ 0x04
CF_DRIVE_BASE           equ 0xE0       ; LBA mode, device 0/master

; Memory decoder: ROM occupies 0000h-3FFFh until an OUT in C0h-FFh with D0=1.
ROM_SIZE                equ 0x4000
ROM_DISABLE_PORT        equ 0xF0
ROM_DISABLE_VALUE       equ 0x01

; Interrupt wiring and priorities: CTC > SIO > PIO.
CTC_IM2_VECTOR          equ 0x40
SIO_IM2_VECTOR          equ 0x50
PIO_IM2_VECTOR          equ 0x60
IM2_TABLE_BASE          equ 0xFE00

; Console settings since the 2026-09-30 crystal upgrade to 7.3728 MHz.
; SIO external clock (same source as PHI) /64 = exactly 115,200 baud
; (zero frequency error). WR4 0xC4 is the field-proven /64 encoding:
; cf_interrupt_test ran it at 3.6864 MHz -> 57600, rom_disable_test at
; 1.8432 MHz -> 28800. The old /32 encoding (3.6864 MHz era) was 0x84.
CONSOLE_BAUD            equ 115200
SIO_WR4_CONSOLE_8N1    equ 0xC4
; CH0: TC=144 at 7.3728 MHz / prescaler 256 fires 200.16 Hz interrupts;
; the tick ISR toggles a phase and counts every second one, so the system
; tick stays 100.08 Hz -- identical to the 3.6864 MHz TC=144 direct rate.
CTC_CH0_100HZ_TC       equ 144
CTC_CH0_100HZ_CTRL     equ 0xA7
CTC_CH2_PS2_CTRL       equ 0xD7
CTC_CHANNEL_RESET      equ 0x03

; WisIOE W5100S NIC card in SLOT1 (50h-5Fh). 8-bit indirect bus mode (module
; M2 pulled high on the card); strobes gated on-card: RDN=/RD|/SLOT1_CS,
; WRN=/WR|/SLOT1_CS. Module ADDR[1:0] on CPU A1:A0 picks the window port.
NIC_MR                  equ 0x50        ; W5100S MR (also the SWR port)
NIC_IDM_ARH             equ 0x51        ; indirect address high byte
NIC_IDM_ARL             equ 0x52        ; indirect address low byte
NIC_IDM_DR              equ 0x53        ; indirect data (offset auto-increments)

; W5100S common-register offsets inside the indirect address window.
NIC_REG_MR              equ 0x0000      ; [RW] reset 0x03; bit7 RST self-clears
NIC_REG_SHAR            equ 0x0009      ; [RW] source hardware address, 6 bytes
NIC_REG_PHYSR           equ 0x003C      ; [RO] PHY/link status
NIC_REG_VERR            equ 0x0080      ; [RO] chip version, always 0x51
                                        ; (0x0039 is PSIDR1, NOT the version!)
NIC_REG_TCNTR           equ 0x0082      ; [RO] 100us ticker, 16-bit free-run
NIC_MR_RESET            equ 0x03
NIC_MR_SWR              equ 0x80
NIC_VERR_VALUE          equ 0x51

; PHYSR bits.
NIC_PHYSR_LNK           equ 0x01        ; 1 = link up
NIC_PHYSR_FSPD          equ 0x02        ; 0 = 100M, 1 = 10M
NIC_PHYSR_FDPX          equ 0x04        ; 0 = full duplex, 1 = half
NIC_PHYSR_CABOFF        equ 0x80        ; 1 = no cable inserted
