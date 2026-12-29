;==============================================================================
; CPMCONF.INC -- CP/M 2.2 port: single source of truth for memory layout,
; disk geometry and CF volume placement.  (P1 design deliverable.)
;
; Included by the CBIOS (CPM/bios/) and the OS.BIN bootstrap loader.
; Host-side tools mirror these values in CPM/tools/cpm_conf.py -- keep in sync.
;
; NOTE: this file defines constants only. asl requires a CPU target, so the
; including source must begin with ".cpu z80" (or be assembled with -cpu z80).
;
; Verified against the assembled BDOS/CCP (see CPM/DESIGN.md):
;   CCP @ D800h  -> ccp.asm 'bdosl' = D800h+800h = E000h  (= BDOS origin) OK
;   BDOS @ E000h -> bdos.asm 'bios' = (E000h+D7Dh & FF00h)+100h = EE00h   OK
; The BIOS jump table MUST be loaded at BIOS_ORIGIN or BDOS calls jump into
; garbage.  BIOS_ORIGIN is derived from the BDOS code end, not free choice.
;==============================================================================

;------------------------------------------------------------------------------
; Memory layout (64 KiB flat RAM; whole space is RAM once ROM is disabled by
; OUT (F0h),01h -- confirmed in emulator/core/bus.py: RAM_SIZE = 0x10000).
;------------------------------------------------------------------------------
ROM_DISABLE_PORT      equ 0F0h        ; GAL_MEM: I/O write C0h-FFh with D0=1
ROM_DISABLE_VALUE     equ 01h

TPA_BASE              equ 0100h       ; .COM load address / TPA start
TPA_TOP               equ 0D800h      ; first addr above TPA; stack grows down
                                      ; from here (CCP sets SP on .COM entry)
CCP_ORIGIN            equ 0D800h      ; CCP (2 KiB): D800h-DFFFh
BDOS_ORIGIN           equ 0E000h      ; BDOS (3453 B): E000h-ED7Dh
BIOS_ORIGIN           equ 0EE00h      ; BIOS jump table (17 x 3 B) + code,
                                      ; region EE00h-FFFFh (4608 B)
BIOS_JT_ENTRIES       equ 17          ; boot..sectran, 3 bytes each

; Low-memory CP/M contract (must be initialised by the bootstrap loader):
;   0000h  warm-boot jump        0003h  IOBYTE        0005h  jmp BDOS entry
IOBYTE_ADDR           equ 0003h
BDOS_JMP_ADDR         equ 0005h       ; address field of 'jmp BDOS' = 0006h
WBOOT_ADDR            equ 0000h

;------------------------------------------------------------------------------
; Disk geometry -- CP/M volume on a raw CF region.  128-byte CP/M sectors.
; SPT=32 makes one track (32*128 = 4096 B) exactly 8 CF sectors (512 B), so
; the 128<->512 translation is a clean block map with no interleave skew.
;
; Capacity note: the original geometry (512 tracks / 2 MiB / DSM=1017 /
; DRM=127) holds 1016 data blocks and 128 directory entries.  The collected
; software tree needs 1320 blocks and 277 directory entries, so the volume is
; enlarged to 1024 tracks / 4 MiB / DSM=2041 / DRM=511 (2034 data blocks,
; 512 directory entries).  Keep tools/cpm_conf.py consumers in sync -- they
; parse this file, so no separate edit is needed there.
;------------------------------------------------------------------------------
DSK_SPT               equ 32          ; 128-B sectors per track
DSK_BSH               equ 4           ; alloc block = 128 * 2^4 = 2048 B
DSK_BLM               equ 15          ; block mask = 2^4 - 1
DSK_EXM               equ 0           ; extent mask
DSK_DSM               equ 2041        ; (1024 - 3) tracks * 2 blocks - 1
DSK_DRM               equ 511         ; last directory entry no. (512 entries)
DSK_CKS               equ 32          ; one checksum per directory record
DSK_OFF               equ 3           ; reserved (system) tracks at start
DSK_TRACKS            equ 1024        ; total tracks (4 MiB / 4096 B per track)
DSK_SEC_PER_BLK       equ 16          ; 2048/128; 2 blocks per track
DSK_BLK_TOTAL         equ 2048        ; 1024 tracks * 2 blocks/track

;------------------------------------------------------------------------------
; CF volume placement.  The CP/M boot CF image is re-partitioned: a small
; FAT16 partition (holds OS.BIN = the CP/M bootstrap, which the frozen ROM
; loads) followed by this raw CP/M volume.  LBA 16384 = the 8 MiB mark.
;------------------------------------------------------------------------------
CF_SECTOR_SIZE        equ 512
SYS_BIOS_COUNT        equ 7           ; EE00..FBFF, leave FC00..FFFF for IRQ workspace
SYS_BDOS_COUNT        equ 7
SYS_CCP_COUNT         equ 4
CPM_VOL_LBA           equ 16384       ; first CF LBA of the CP/M volume
CPM_VOL_SECTORS       equ 8192        ; 8192 * 512 B = 4 MiB
CF_PER_CPM_TRACK      equ 8           ; 4096 B track / 512 B
CF_PER_CPM_SECTOR     equ 4           ; 512 B / 128 B  (4 CP/M secs per CF sec)


; CP/M sector (track t 0-based, sector s 1-based) -> CF LBA + 128-B offset:
;   linear = t*DSK_SPT + (s-1)
;   LBA    = CPM_VOL_LBA + linear / CF_PER_CPM_SECTOR
;   off    = (linear mod CF_PER_CPM_SECTOR) * 128

;------------------------------------------------------------------------------
; Interrupts / console (P2 will flesh these out)
;------------------------------------------------------------------------------
; CP/M 2.2 convention: run with interrupts under BIOS control.  First bring-up
; uses IM1 + DI; the 100 Hz CTC tick is left alone until console timing needs it.
IM_MODE_BOOT          equ 1           ; IM1 after ROM disable

;------------------------------------------------------------------------------
; Console hardware -- SIO channel A (mirrors software/src/common/HW.INC and
; emulator/devices/sio.py).  Polled 115200 8N1; CONST/CONIN/CONOUT use these.
; Reading SIO_A_CTRL returns RR0 status; reading SIO_A_DATA pops the RX FIFO.
;------------------------------------------------------------------------------
SIO_A_DATA            equ 00h         ; SIO A data (read = RX byte, write = TX)
SIO_A_CTRL            equ 01h         ; SIO A control (write) / RR0 status (read)
SIO_B_CTRL            equ 03h         ; SIO B control (channel reset only)
SIO_RR0_RX_AVAIL      equ 01h         ; RR0 bit 0: received character available
SIO_RR0_TX_EMPTY      equ 04h         ; RR0 bit 2: transmit buffer empty
SIO_WR4_CONSOLE_8N1   equ 0C4h        ; WR4: external clock /64 = 115200 baud

;------------------------------------------------------------------------------
; Disk hardware -- CompactFlash, 8-bit PIO taskfile (mirrors HW.INC).  The CBIOS
; disk driver reads/writes 512-byte CF sectors; the 128<->512 mapping lives in
; disk.inc.  ATA register set on the CS0 window (10h-17h) + control (1Eh).
;------------------------------------------------------------------------------
CF_DATA               equ 10h         ; ATA data (read/write)
CF_ERROR              equ 11h         ; ATA error (read) / features (write)
CF_SECCOUNT           equ 12h         ; sector count
CF_LBA0               equ 13h         ; LBA bits 0-7
CF_LBA1               equ 14h         ; LBA bits 8-15
CF_LBA2               equ 15h         ; LBA bits 16-23
CF_DRIVE_HEAD         equ 16h         ; drive/head (LBA mode: E0h | LBA24-27)
CF_STATUS             equ 17h         ; status (read) / command (write)
CF_COMMAND            equ 17h
CF_ALT_STATUS         equ 1Eh         ; alternate status (read; BSY/DRQ here)
CF_DEV_CONTROL        equ 1Eh         ; device control (write; SRST)
CF_DRIVE_BASE         equ 0E0h        ; LBA mode, device 0/master
ATA_CMD_READ_SECTORS  equ 20h
ATA_CMD_WRITE_SECTORS equ 30h
ATA_CMD_SET_FEATURES  equ 0EFh
ATA_FEATURE_8BIT      equ 01h
ATA_DEV_CONTROL_SRST  equ 04h         ; device reset (active high for 5 ms, then 0)
; (CF_SECTOR_SIZE = 512 is defined above, in the CF volume placement section.)
