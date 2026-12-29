"""Boot PLAYER with the existing board test card. No SD writes or audio output."""
from run_player import ROOT, boot
from emulator.devices.sd import board_card
from emulator.devices.media import MOVIE, MUSIC, PHOTO, WIDE
from emulator.ui.screen import render_graphics

out = ROOT / "tmp/player"
out.mkdir(parents=True, exist_ok=True)


def run(n):
    m.run_ticks(n * 1000000)

def key(k, n=2):
    b.push(bytes([k]) if isinstance(k, int) else k.encode())
    run(n)

def snap(name):
    render_graphics(g.pages[g.page_active]).save(out / (name + ".png"))
    print(name, g.media.mode, g.media.position, flush=True)

def select(index, mode):
    key("o", 7)
    key(21, 3)
    for _ in range(index):
        key(18, 3)
    key(13, 9 if mode == MUSIC else 3)
    assert g.media.mode == mode, (mode, g.media.mode, g.media.status())
    assert not g.media.error

card = board_card()
try:
    m, b = boot(card)
    g = m.gpu
    snap("open")
    key(17, 3)
    key(13, 3)  # HZK16.FNT is not playable
    assert g.media.mode is None
    key(27, 4)
    from emulator.devices.ps2 import PS2
    ps = PS2(m)
    ps.key("Alt_L", True)
    run(3)
    ps.key("Alt_L", False)
    run(1)
    key(13, 7)  # File > Open
    key(13, 12)
    assert g.media.mode == MOVIE and g.media.position > 3200
    key("p", 4)
    snap("stopped")
    assert g.media.mode is None
    key("p", 2)
    assert g.media.mode == MOVIE
    key("p")
    select(2, MUSIC)
    run(10)
    snap("music")
    label = bytes(g.pages[g.page_active])[184*640:280*640]
    run(1)
    assert label != bytes(g.pages[g.page_active])[184*640:280*640]
    old = g.media.position
    assert g.pages[g.page_active][0] == 219
    key("h", 12)
    snap("hidden")
    assert g.media.position > old
    assert g.pages[g.page_active][0] == 1
    key("h", 12)
    key("p", 8)
    snap("record")
    assert g.media.mode is None
    select(3, WIDE)
    assert len(g.media.frame) == 614400
    key(27)
    select(4, PHOTO)
    assert len(g.media.frame) == 307200
    key("p")
    key(27, 4)
    snap("menu")
    key(18)
    key(13, 6)
    assert b.text().rstrip().endswith("/>"), b.text()[-80:]
    print("Board files OK")
finally:
    m.close()
    card.close()

# Card absence must leave the menu usable.
m, b = boot(None)
g = m.gpu
try:
    snap("no-card")
    key(27, 3)
    key("q", 5)
    assert b.text().rstrip().endswith("/>")
finally:
    m.close()

# Exercise nested directory navigation and paging in a private FAT32
# header. Only the existing short test clips are mapped as media.
from emulator.devices.sd import FolderCard
import struct
base = ROOT / "Tang-nano-20k(FPGA gpu)/impl/baseline-check"
card = FolderCard({"CHECK.AV":base/"check.av", "CHECK.PCM":base/"check.pcm"})
start = card.data + 64
for j in range(11):
    struct.pack_into("<11sB", card.header, start+j*32, f"FILE{j:04d}TXT".encode(), 32)
# Allocate an empty directory in a free cluster following the files.
struct.pack_into("<11sB14xH", card.header, start+11*32, b"FOLDER     ", 16, 500)
struct.pack_into("<I", card.header, (2048+32)*512+500*4, 0xfffffff)
try:
    m, b = boot(card)
    g = m.gpu
    key(24, 7)
    key(22, 3)
    key(13, 6)
    snap("folder")
    key(8, 6)
    key(23, 6)
    key(13, 3)
    assert g.media.mode == MOVIE
    run(10)
    assert g.media.mode is None
    snap("ended")
    select(1, MUSIC)
    run(15)
    assert g.media.mode is None
    key("q", 5)
    assert b.text().rstrip().endswith("/>")
    print("Directory, paging, end of stream and no-card checks OK")
finally:
    m.close()
    card.close()

