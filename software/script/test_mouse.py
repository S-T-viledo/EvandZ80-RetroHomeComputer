"""Exercise the actual ZE against a timed PS/2 port model (pip install z80)."""
from pathlib import Path
import z80


def run(period, fault=None, kernel=False):
    m = z80.Z80Machine()
    m.set_memory_block(0x1000, (Path(__file__).resolve().parents[1] /
                                "bin/MSDIAG.ZE").read_bytes()[16:])
    m.pc, m.sp = 0x1000, 0xc000
    m.set_breakpoint(8)
    m.memory[8] = 0xc9
    if kernel:
        m.clear_breakpoint(8)
        m.set_memory_block(8, bytes.fromhex('c3 08 d0'))
        m.set_memory_block(0xd000, (Path(__file__).resolve().parents[1] /
                                    "bin/OS.BIN").read_bytes()[16:])
        # Each RST returns to a breakpoint. Queue Set-2 A (1C) in CH2 ring.
        m.set_memory_block(0xfd00, bytes([0,0,0,1,1,1,0,0,0,0,1]))
        m.memory[0xff14] = 11
        services = iter([21, 30, 48, 47, 48, 33, 49, 48])
        m.set_memory_block(0x1000, bytes([0xcf, 0]))
        m.set_breakpoint(0x1001)
        service = m.a = next(services)
    commands = []
    log = []
    elapsed = 0
    start = None
    latch = 255
    replies = [[250, 170, 0], [250], [250, 0x19, 254, 200]]
    bits = []
    writes = []
    controls = []

    def now():
        return elapsed + 50000 - m.ticks_to_stop

    def output(port, value):
        nonlocal start, latch, bits, writes
        if port & 255 == 10:
            return
        if port & 255 == 5:
            controls.append(value)
            return
        if latch == 55 and value == 183:
            start = now() + 3000
            bits = []
            for byte in replies[len(commands)]:
                bits += [0] + [(byte >> i) & 1 for i in range(8)]
                bits += [1 ^ (byte.bit_count() & 1), 1, 1]
            if fault == "parity":
                bits[9] ^= 1
            writes = []
            commands.append(writes)
        latch = value
        if start and 0 <= now() - start < period * 10:
            writes.append(((now() - start) // period, (value >> 6) & 1,
                           (now() - start) % period))

    def sample(port):
        if start is None or now() < start or fault == "silent":
            return 255 if latch & 8 else 253
        n, phase = divmod(now() - start, period)
        if n < 11:
            data = 0 if n == 10 else (latch >> 6) & 1
        elif 13 <= n < 13 + len(bits) and (n - 13) % 12 != 11:
            data = bits[n - 13]
        else:
            return 255 if latch & 8 else 253
        return 207 | data << 4 | int(phase >= period // 2) << 5

    m.set_input_callback(sample)
    m.set_output_callback(output)
    for _ in range(150):
        m.ticks_to_stop = 50000
        m.run()
        elapsed += 50000 - m.ticks_to_stop
        if kernel:
            if m.pc != 0x1001:
                continue
            if service in (21, 30) or (service == 48 and not commands):
                assert m.f & 1
            elif service == 48 and controls[-2] == 243:
                assert m.f & 1
            elif service == 48:
                assert (m.a, m.b, m.hl, m.de, m.f & 1) == (1, 25, 65534, 200, 0)
            elif service == 33:
                assert m.l == ord('a'), m.l
            else:
                assert not m.f & 1
            service = next(services, None)
            if service is None:
                break
            m.a, m.pc = service, 0x1000
            continue
        if m.pc != 8:
            continue
        if m.a == 1:
            log.append(bytes(m.memory[m.hl:m.hl+80]).split(b'\0')[0].decode())
        elif m.a == 0:
            log.append(chr(m.e))
        elif m.a == 33:
            m.l = ord('Q')
        elif m.a == 32:
            break
        m.pc = m.memory[m.sp] + 256 * m.memory[m.sp+1]
        m.sp += 2
    else:
        raise AssertionError(log)
    result = ''.join(log)
    print(period, fault, result)
    assert controls[-3:] == [207, 243, 7]
    if not kernel:
        assert {None: '19 FE C8', 'silent': '01 FF', 'parity': '06 FF'}[fault] in result
    if not fault:
        assert len(commands) == 3
        for cmd, trace in zip([255, 240, 235], commands):
            expected = [(cmd >> i) & 1 for i in range(8)] + [1 ^ (cmd.bit_count() & 1), 1]
            assert [(n, v) for n, v, t in trace] == list(enumerate(expected)), trace
            assert all(t < period // 2 for n, v, t in trace), trace


if __name__ == '__main__':
    for period in [738, 550, 444]:
        run(period)
        run(period, kernel=True)
    run(550, 'silent')
    run(550, 'parity')
