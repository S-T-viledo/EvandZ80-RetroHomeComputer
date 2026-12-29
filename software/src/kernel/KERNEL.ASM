; Z80 OS V1 minimal RAM kernel used to validate the complete ROM loader handoff.

        org     0x0000
        include "/SRC/COMMON/HW.INC"
        include "/SRC/COMMON/ABI.INC"
        include "/SRC/COMMON/ERRORS.INC"
        include "/SRC/COMMON/FORMATS.INC"
        phase   KERNEL_BASE

        jp      kernel_entry
        defs    KERNEL_SYSCALL_GATE - $, 0xFF
kernel_gate:
        jp      kernel_syscall_dispatch

kernel_entry:
        di
        ld      sp, KERNEL_STACK_TOP
        xor     a
        ld      (ms_active), a
        call    sio_a_init
        ld      hl, kernel_banner
        call    sio_puts

        call    verify_low_ram_mapping
        jr      c, kernel_mapping_failed
        ld      hl, kernel_mapping_ok
        call    sio_puts

        ; The RAM kernel owns the device after ROM handoff. Re-establish the
        ; hardware-proven reset + 8-bit PIO state instead of assuming the
        ; loader's transient ATA mode remains suitable for later writes.
        call    cf_init_8bit
        jr      c, kernel_shell_failed
        ; C200h ROM handoff is now application RAM. Preserve it once before
        ; any enlarged application loads, so warm resets can remount CF.
        ld      a, (kernel_boot_saved)
        or      a
        jr      nz, kernel_boot_ready
        ld      hl, 0xC200
        ld      de, kernel_boot_handoff
        ld      bc, 34
        ldir
        ld      a, 1
        ld      (kernel_boot_saved), a
kernel_boot_ready:
        call    fat16_init
        jr      c, kernel_shell_failed

        call    shell_load_from_cf
        jr      c, kernel_shell_failed
        ld      hl, kernel_shell_ok
        call    sio_puts

        ; GPU is optional. Probe/recover it before enabling IM2, but never make
        ; a missing expansion card fatal to the serial console or filesystem.
        call    gpu_init
        jr      c, kernel_gpu_unavailable
        call    gpu_console_init
        jr      c, kernel_gpu_unavailable
        ld      hl, kernel_gpu_ok
        call    sio_puts
        jr      kernel_gpu_done
kernel_gpu_unavailable:
        xor     a
        ld      (GPU_AVAILABLE), a
        ld      hl, kernel_gpu_missing
        call    sio_puts
kernel_gpu_done:

        call    kernel_interrupts_init
        ld      hl, kernel_interrupts_ok
        call    sio_puts
        jp      SHELL_ENTRY
kernel_stop:
        jp      kernel_stop

kernel_mapping_failed:
        ld      hl, kernel_mapping_fail
        call    sio_puts
        jp      kernel_stop

kernel_shell_failed:
        ld      hl, kernel_shell_fail
        call    sio_puts
        jp      kernel_stop


; The C600h trampoline installed these vectors only after disabling the ROM.
verify_low_ram_mapping:
        ld      a, (RESET_VECTOR)
        cp      0xC3
        jr      nz, verify_mapping_fail
        ld      hl, (RESET_VECTOR + 1)
        ld      de, KERNEL_BASE
        or      a
        sbc     hl, de
        jr      nz, verify_mapping_fail
        ld      a, (SYSCALL_VECTOR)
        cp      0xC3
        jr      nz, verify_mapping_fail
        ld      hl, (SYSCALL_VECTOR + 1)
        ld      de, KERNEL_SYSCALL_GATE
        or      a
        sbc     hl, de
        jr      nz, verify_mapping_fail

        ; Confirm that an address formerly covered by ROM is now writable RAM.
        ld      hl, 0x2000
        ld      a, (hl)
        ld      d, a
        ld      (hl), 0xA5
        ld      a, (hl)
        cp      0xA5
        jr      nz, verify_mapping_restore_fail
        ld      (hl), 0x5A
        ld      a, (hl)
        cp      0x5A
        jr      nz, verify_mapping_restore_fail
        ld      a, d
        ld      (hl), a
        or      a
        ret
verify_mapping_restore_fail:
        ld      a, d
        ld      (hl), a
verify_mapping_fail:
        scf
        ret

        include "/SRC/KERNEL/FAT16/STATE.INC"
        include "/SRC/COMMON/U32.ASM"
        include "/SRC/COMMON/CFPIO.ASM"
        include "/SRC/COMMON/CFWRITE.ASM"
        include "/SRC/KERNEL/FAT16/FAT16.ASM"
        include "/SRC/KERNEL/SHLD.ASM"
        include "/SRC/KERNEL/IRQ.ASM"
        include "/SRC/KERNEL/GPU_GFX.ASM"
        include "/SRC/KERNEL/KEYBOARD.ASM"
        include "/SRC/COMMON/MOUSE.INC"
        include "/SRC/KERNEL/GPU.ASM"
        include "/SRC/COMMON/SIOCORE.ASM"
        include "/SRC/KERNEL/CONSOLE.ASM"
        include "/SRC/KERNEL/APP_EXEC.ASM"
        include "/SRC/KERNEL/SYSCALL.ASM"

kernel_banner:
        defb    13, 10
        defm    "[Z80 RAM]"
        defb    13, 10
        defm    "OS CRC PASS"
        defb    13, 10, 0
kernel_mapping_ok:
        defm    "RAM PASS"
        defb    13, 10, 0
kernel_shell_ok:
        defm    "SHELL READY"
        defb    13, 10, 0
kernel_interrupts_ok:
        defm    "IM2 100Hz PS/2; Ctrl+Alt+Del reset"
        defb    13, 10, 0
kernel_gpu_ok:
        defm    "GPU 80x30 READY"
        defb    13, 10, 0
kernel_gpu_missing:
        defm    "SIO only"
        defb    13, 10, 0
kernel_mapping_fail:
        defm    "KERNEL FAIL: RAM vectors"
        defb    13, 10, 0
kernel_shell_fail:
        defm    "KERNEL FAIL: SHELL.BIN"
        defb    13, 10, 0

kernel_boot_saved:       defb 0
kernel_boot_handoff:     defs 34, 0

        dephase
