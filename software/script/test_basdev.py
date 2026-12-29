"""BASIC integration tests with a disposable CF, PS/2 and GPU."""
from run_basic import ROOT, BIN, Machine, ScriptedBackend
from emulator.tools.make_cf_image import software_card
from emulator.devices.ps2 import PS2

m = Machine(
    rom=(ROOT / "rom/bin/bootrom.bin").read_bytes(),
    cf_image=software_card(BIN, [BIN.parent / "src/app/basic/AVDEMO.BAS"]),
)
b = ScriptedBackend()
m.set_serial_backend(b)
ps = PS2(m)
g = m.gpu


def run(t):
    m.run_ticks(int(t * 1000000))


def send(line, limit=40):
    before = len(b.text())
    b.push_line(line)
    for i in range(limit):
        run(0.5)
        out = b.text()[before:]
        if line not in out:
            continue
        out = out[out.index(line):]
        if "READY> " in out:
            break
    assert not g.fifo_error, (line, out)

    assert "READY> " in out
    return out


run(14)
m.enable_flat_ram()
send("RUN /BIN/BASIC.ZE", 80)
# Check actual result lines, excluding the command echoed by the console.
def result(expr):
    out = send("PRINT " + expr)
    return out.split("\r\n")[1]


send("NEW")
free = int(result("FRE"))
assert free > 34000
for expr, expected in [
    ("2147483647", "2147483647"),
    ("-2147483648", "-2147483648"),
    ("70000*30000", "2100000000"),
    ("-123456789/3", "-41152263"),
    ("2+3*4", "14"),
    ("1.5*2.25", "3.375"),
    ("(1.25+2)*4", "13"),
    ("2.0/3", "0.666667"),
    ("0.0000234", "2.34E-5"),
    ("INT(-5.75)", "-5"),
    ("FLOAT(7)/2", "3.5"),
    ("1/0", "?DIVISION BY ZERO"),
]:
    actual = result(expr)
    assert actual == expected, (expr, actual)

send("A=100000")
send("DIM A(15,30)")
send("DIM B(12)")
send("B(2)=15")
send("A(B(2),30)=3.125")
assert result("A(15,30)+A") == "100003"
assert result("A(15,30)") == "3.125"
assert result("A(0,0)") == "0"
assert result("A(16,0)") == "?SUBSCRIPT"
assert result("A(0)") == "?SUBSCRIPT"
assert result("B(-1)").startswith("?")
assert int(result("FRE")) == free - (16 * 31 + 13) * 5
assert "?PROGRAM FULL" in send("DIM C(500,500)")
assert result("A(15,30)") == "3.125"
send("NEW")
assert int(result("FRE")) == free
send(f"DIM D({free // 5 - 1})")
send("D(0)=42")
assert "?PROGRAM FULL" in send("1 PRINT 9")
assert result("D(0)") == "42"
send("NEW")
for cmd in [
    "10 DIM X(300)",
    "20 FOR I=300 TO 298 STEP -1",
    "30 X(I)=I*100000",
    "40 NEXT I",
    "50 FOR J=1 TO 2 STEP 0.5",
    "60 IF J>1 THEN PRINT X(299)/100000+J",
    "70 NEXT J",
]:
    send(cmd)
for _ in range(2):
    assert "300.5\r\n301\r\n" in send("RUN")
send("NEW")
send("10 FOR I=2147483647 TO 2147483647")
send("20 PRINT I")
send("30 NEXT I")
assert "2147483647\r\nREADY" in send("RUN")
send("NEW")

assert "7\r\n" in send("PRINT 3+4")
for line in ["300 NEXT I", "10 FOR I=1 TO 3", "20 PRINT I;", "250 PRINT 99", "250"]:
    send(line)
assert "123" in send("RUN")
assert "OK" in send("SAVE /TEST.BAS")
send("NEW")
assert "OK" in send("LOAD /TEST.BAS")
assert "300 NEXT I" in send("LIST")
assert "123" in send("RUN")
for line in [
    "SCREEN 1",
    "CLS 0",
    "FILL 320,300,40,80,28",
    "LINE 0,0,639,479,255",
    "PLOT 437,444,248",
    "RECT 20,20,31,20,12",
    "TRI 10,10,50,10,10,50,224",
    'DRAW 320,44,255,"TEST"',
    "CURSOR 501,341,1",
    "FLIP",
]:
    assert "?" not in send(line)
assert g.mode_active and (g.curs_x, g.curs_y) == (501, 341)
frame = g.display_frame()
assert frame[320 * 640 + 330] == 28 and frame[444 * 640 + 437] == 248
assert frame[16 * 640 + 16] == 224 and frame[20 * 640 + 49] == 12
for ch in [0, 1, 2, 4, 5, 6, 7]:
    send(f"NOTE {ch},69,10,16")
    assert (g.psg.period[ch], g.psg.gain[ch], g.psg.shape[ch]) == (254, 10, 16)
send("NOISE 5,7")
assert g.psg.gain[3] == 7 and g.psg.noise == 5
send("SILENCE")
assert not any(g.psg.gain) and not any(g.psg.period)
assert "?DEVICE" in send("PLOT 640,480,1")
assert not g.mode_active and not g.curs_enable
assert "?" not in send("MOUSEON")
ps.move(12, -5, 1)
run(0.3)
send("MOUSE X,Y,B")
for var, value in zip("XYB", [12, 251, 1]):
    assert str(value) in send("PRINT " + var)
assert "?" not in send("TICKS L,H")
assert "?" in send("SAVE /TEST.BAS")
send("MOUSEOFF")
assert "OK" in send("LOAD /BIN/AVDEMO.BAS")
out = send("RUN", 140)

assert "GPU + PSG OK" in out and "?" not in out
assert not g.mode_active and not any(g.psg.gain)
send("NEW")
for cmd in ["10 SCREEN 1", "20 SOUND 4,254,10,0", "30 GOTO 30"]:
    send(cmd)
b.push_line("RUN")
run(3)
assert g.mode_active and g.psg.gain[4] == 10
b.push(bytes([27]))
run(3)
assert not g.mode_active and not any(g.psg.gain)
b.push_line("Q")
run(3)
assert "/>" in b.text()[-100:]
m.close()
from run_basic import boot, export
from pathlib import Path
import tempfile

with tempfile.TemporaryDirectory(dir=BIN.parent) as tmp:
    folder = Path(tmp)
    src = "".join(f"{i} REM " + "X" * 26 + "\r\n" for i in range(1, 1001))
    src += "1001 PRINT 12345678\r\n"
    (folder / "BIG.BAS").write_bytes(src.encode())
    (folder / "BAD.BAS").write_bytes(b"20 PRINT 2\r\n10 PRINT 1\r\n")
    m = boot(folder, True)
    g = m.gpu
    b = m._serial_backend
    assert "GPU + PSG OK" in send("RUN", 140)
    assert "OK" in send("SAVE /DEMO.BAS")
    assert "OK" in send("LOAD /BIN/ARRAY.BAS")
    table = send("RUN", 120)
    assert "20307.5\r\n2" in table and "60307.5\r\nRATIO" in table
    assert "OK" in send("LOAD /BIG.BAS", 700)
    assert "12345678" in send("RUN")
    assert "?FILE" in send("LOAD /BAD.BAS")
    assert "12345678" in send("RUN")
    assert "OK" in send("SAVE /COPY.BAS", 700)
    send("NEW")
    assert "OK" in send("LOAD /COPY.BAS", 700)
    assert "12345678" in send("RUN")
    export(m.cf._media, folder)
    assert (folder / "COPY.BAS").read_bytes() == src.encode()
    assert b"10 SCREEN 1" in (folder / "DEMO.BAS").read_bytes()
    m.close()
print("BASIC OK")
