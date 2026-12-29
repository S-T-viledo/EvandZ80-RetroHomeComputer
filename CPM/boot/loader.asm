; OS.BIN: ROM loads this at D000h. Load the resident BIOS, which loads
; BDOS and CCP on both cold and warm boots.
            .cpu z80
            org 0D000h
            include "CPMCONF.INC"

start:
            di
            ld      a,ROM_DISABLE_VALUE
            out     (ROM_DISABLE_PORT),a
            im      1
            ld      sp,0D700h
retry:
            call    cf_init_8bit
            jr      c,retry
            ld      hl,BIOS_ORIGIN
            ld      de,CPM_VOL_LBA
            ld      b,SYS_BIOS_COUNT
            call    load_block
            jr      c,retry
            jp      BIOS_ORIGIN

            include "cfdrv.inc"
            include "load_block.inc"
            end
