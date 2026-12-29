# 8-bits Z80 SBC Hardware Emulator

A functional emulator of the 8-bits Z80 single-board computer. The Z80 runs
the board ROM, kernel, shell and applications. Peripherals advance in batches
of CPU T-states. Timing-sensitive measurements still require the board.

## Why hardware-only?

The emulator is written against the physical hardware (the GAL `.pld` source,
the schematics, the FPGA RTL, and the chip datasheets), not against the OS.
This means:

* Change the kernel? The emulator still works.
* Rewrite the shell? The emulator still works.
* Change the system-call ABI? The emulator still works.
* Run a different OS entirely? The emulator still works.

The same way an x86 emulator runs both Windows and Linux, this emulator runs
whatever software you put on the CF card -- as long as it talks to the hardware
the same way.

## Architecture

```
emulator/
  core/
    z80cpu.py       Z80 CPU wrapper (IM2, ticks, register access)
    bus.py          GAL_MEM + GAL_IO decode, ROM/RAM, I/O dispatch, INT line
    machine.py      Wires CPU + bus + devices + backends; run/step/reset
  devices/
    base.py         Peripheral base class
    ctc.py          Z8430 CTC (ports 08h-0Bh) -- 100 Hz tick, PS/2 clock
    sio.py          Z8430 SIO (ports 00h-03h) -- serial console
    pio.py          Z8431 PIO (ports 04h-07h) -- PS/2 keyboard, parallel I/O
    compact_flash.py ATA/PIF CF (ports 10h-1Fh) -- OS.BIN boot media
    gpu.py          Tang Nano 20K GPU (ports 40h-4Fh) -- text + 640x480x8
    w5100s.py       W5100S NIC (ports 50h-53h) -- 8-bit indirect bus
  backends/
    serial_backend.py  Host side of the SIO console (serial/stdio/file/scripted)
  ui/
    vga.py          GPU framebuffer renderer (headless PPM / PIL window)
    screen.py       GPU screen renderer (8x16 font text + RGB332 graphics)
    window.py       GUI window: screen + console + debugger panels
  debugger/
    core.py         Front-end agnostic debug session (step/break/regs/mem/disasm)
    cli.py          Interactive terminal debugger
  tests/
    test_gal_decode.py  GAL_MEM/GAL_IO truth-table tests
    test_boot.py        ROM boot smoke test
    test_devices.py     Peripheral register tests
    run_tests.py        Test runner
  __main__.py       CLI entry point (--gui / --debug / plain run)
```

## Debugging

Two front-ends share the same :mod:`emulator.debugger.core` session, so
breakpoints, stepping, registers, memory and disassembly behave identically in
both.

### Terminal debugger (for non-graphical programs)

Best for compilers, interpreters, daemons -- anything that doesn't need the
screen.  Runs in the console; the serial console can be wired to stdio at the
same time.

```bash
python -m emulator --debug
```

Commands at the `(z80)` prompt:

| Command | Meaning |
|---|---|
| `s` / `step` | single-step one instruction |
| `n` / `next` | step over (a CALL returns in one step) |
| `c` / `continue` | run until a breakpoint |
| `run [ticks]` | run N T-states (default: until breakpoint) |
| `b [addr]` | set / list breakpoints |
| `d addr` / `db` | delete one / all breakpoints |
| `r` / `registers` | show the register file |
| `x [addr] [count]` | hex dump memory (default: PC, 16 bytes) |
| `dis [addr] [count]` | disassemble (default: PC, 8 instructions) |
| `p expr` | evaluate an expression (regs, `[mem]`, `+ - * / & \| ^ << >>`) |
| `io` | show recent I/O port activity |
| `rom` | show ROM-enable / RAM state |
| `reset` | hardware reset |
| `q` | quit |

### GUI window

Run from the repository root with a Python build that includes Tk.

```powershell
python -m pip install z80 Pillow sounddevice
python -m emulator --gui
```

The window loads `rom/bin/bootrom.bin` and builds an in-memory FAT16 card with
`software/bin/OS.BIN`, `SHELL.BIN` and all ZE and DAT files under `/BIN`. Restarting
discards changes. Supply your own images with the following options.

```powershell
python -m emulator --gui --rom rom/bin/bootrom.bin --cf cf.img --sd sd.img
```

* Click the GPU panel to capture the keyboard and mouse. The first click
  only captures. F12 releases both and focuses the debugger. Focus loss
  releases held keys and buttons. Use a US keyboard layout for punctuation.
* Type `RUN /BIN/PIXEL3.ZE` at the Shell prompt, drag a title bar, then press
  Q. Try `RUN /BIN/VOXEL.ZE` for relative mouse movement and WASD. The optional
  SD image is read-only. The SIO A entry sends a separate serial line on Enter.
* Text and graphics use a 640×480 RGB332 display. Keep the FPGA source tree
  alongside the emulator for the normal and bold 8×16 font ROM.
* Guest PSG writes drive the default audio device at 48 kHz. Use `--mute`
  to skip opening it. Missing sounddevice or a failed device open leaves
  the GUI usable. The host samples register state once per 512-frame block.
  Very short writes, phase, timing and audio/video sync can differ from the
  board. The mixer adds mono SD PCM at half gain.
* Break pauses execution. Use Step, StepOver, Run or Reset (then Run).
  The debugger accepts commands such as `b 0x1000`, `d 0x1000`, `r` and
  `dump 0xd000 64`. The CPU targets 7.3728 MHz subject to host performance.
  Keyboard bits use IM2 vector 44h and the mouse uses timed remote-mode
  exchanges on PIO A. These are functional models of the baseline drivers.

### Pack and mount a read-only SD image

All modes use the same launcher. Without --sd the slot is empty, even if
sd.img exists. The ROM and CF defaults are shared across GUI, debugger and
batch mode. Use --no-cf for a bare ROM boot. Custom CF images are used as-is.

~~~powershell
# Pack a flat directory of ASCII 8.3 files.
python -m emulator.tools.make_sd_image --source D:/TF -o custom.img
python -m emulator --gui --sd custom.img
~~~

The packer writes an MBR, a FAT32 partition, two FAT copies, FSInfo and a
backup boot sector. Files are contiguous. Choose an output outside the source
folder. Existing outputs are protected unless --force is given. Repack after
changing files or mount a folder directly with --sd D:/TF. The virtual CF
and the SD image are independent.
