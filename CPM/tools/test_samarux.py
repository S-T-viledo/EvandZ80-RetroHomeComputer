#!/usr/bin/env python3
"""test_samarux.py -- run SamaruX on the emulated 8-bits Z80 CP/M host.

Boots the frozen ROM with a CP/M volume that has SamaruX installed (see
make_samarux_cf.py) and exercises both shell flavours through the SIO
console:

  SX2 (every command built-in)
      startup banner + PROFILE.SX login (batch/if/read/goto/env/alias/
      diralias), echo, env, ls, cat, output redirection (>), pipes (|),
      history, aliases, exit back to CCP.
  SX (external commands)
      startup + login, an external command loaded as a PRL (cat.x), and
      exit back to CCP.

Known limitations of the prebuilt SamaruX binaries on this host (root-caused
during bring-up, see CPM/README.md):

  - `man`, and cat/grep of files larger than one 16 KiB extent, hang inside
    the MESCC runtime's stdio read loop.  CP/M's own TYPE reads the very same
    multi-extent files fine (verified), so this is a limitation of the
    shipped SX/SX2 binaries, not of the CP/M 2.2 port.
  - the SX2 flavour runs with the stack at E000h and the heap right after the
    44 KiB image, so the full 33-line PROFILE.SX leaves it little headroom and
    the `mem` diagnostic can misbehave.  The core commands are unaffected; the
    smaller SX flavour (23 KiB image) has more heap room.

Usage:
    python CPM/tools/test_samarux.py
"""
from pathlib import Path
import sys

CPM = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(CPM.parent))

from make_samarux_cf import build_samarux_image
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend

CHUNK = 250_000            # ticks per output poll
BOOT_MAX = 15_000_000      # ROM -> OS.BIN -> BIOS/BDOS/CCP -> A>
SHELL_MAX = 30_000_000     # .COM load (SX2.COM is 44 KiB) + profile batch
LOGIN_MAX = 25_000_000     # the MESCC runtime stalls a while after 'read USER'
CMD_MAX = 12_000_000       # a shell command (file I/O goes through the CF)
PROMPT = "] $ "            # tail of the profile prompt "[%u@%w] %$ "
BANNER = "__ _ _ __ ___"   # ASCII-art substring of BANNER.TXT


def main():
    rom = CPM.parent / "rom/bin/bootrom.bin"
    image, _, _ = build_samarux_image(CPM / "samarux")
    machine = Machine(rom=rom.read_bytes(), cf_image=image)
    serial = ScriptedBackend()
    machine.set_serial_backend(serial)

    def wait_for(marker, max_ticks, count=0):
        """Run the CPU until `marker` occurs more than `count` times."""
        ticks = 0
        while ticks < max_ticks:
            machine.run_ticks(CHUNK)
            ticks += CHUNK
            if serial.text().count(marker) > count:
                return True
        return False

    def fail(what):
        raise AssertionError("%s\n--- console tail ---\n%r"
                             % (what, serial.text()[-600:]))

    def step(command, *expected, prompt=PROMPT, max_ticks=CMD_MAX):
        """Send a command line, wait for the next prompt, check the output."""
        before = len(serial.text())
        seen = serial.text().count(prompt)
        serial.push(command.encode("ascii") + b"\r")
        if not wait_for(prompt, max_ticks, seen):
            fail("timeout after %r" % command)
        out = serial.text()[before:]
        for part in expected:
            if part not in out:
                fail("%r: missing %r" % (command, part))
        print("PASS", command)
        return out

    def login(user):
        """Answer the PROFILE.SX 'login:' prompt and wait for the shell."""
        seen = serial.text().count(PROMPT)   # prompts already on screen
        serial.push(user.encode("ascii") + b"\r")
        if not wait_for(PROMPT, LOGIN_MAX, seen):
            fail("login %s" % user)
        out = serial.text()
        for part in ("Hi %s welcome to SamaruX!" % user, "[%s@A00" % user):
            if part not in out:
                fail("login %s: missing %r" % (user, part))
        print("PASS login %s (profile: banner/if/read/goto/env/alias/diralias)"
              % user)

    try:
        if not wait_for("A>", BOOT_MAX):
            fail("boot")
        print("PASS boot")

        # ---- SX2: every command built-in ----
        step("SX2", "SamaruX v3.01", "CP/M v2.2", "built-in commands",
             BANNER, "login: ", prompt="login: ", max_ticks=SHELL_MAX)
        login("testuser")

        step("echo hello samarux", "hello samarux")
        step("env", "TERM = vt52", "USER = testuser")
        step("ls", "sx2", "profile")          # RtPrintFcx lowercases names
        step("echo cat test > catme.txt")
        step("cat catme.txt", "cat test")
        step("echo pipe test | cat", "pipe test")
        step("history", "hello samarux")
        step("alias", "logout")
        step("exit", "A>", prompt="A>")

        # ---- SX: external commands loaded as PRL ----
        step("SX", "SamaruX v3.01", BANNER, "login: ",
             prompt="login: ", max_ticks=SHELL_MAX)
        login("tester")

        step("echo external test > ext.txt")
        step("cat ext.txt", "external test")   # external cat.x via LoadPrl
        step("exit", "A>", prompt="A>")

        print("ALL PASS")
    finally:
        machine.close()


if __name__ == "__main__":
    main()