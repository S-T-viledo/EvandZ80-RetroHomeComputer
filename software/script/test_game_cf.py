"""Exercise real Shell paths on disposable FAT16 media, without modifying a CF."""
import shutil
import tempfile
from pathlib import Path
from run_voxel import BIN, ROOT, Machine, ScriptedBackend, read_rom, build

GAMES = {'PRISM': (60*640+180,127), 'RIVIERA': (49*640+318,253)}

def check():
    with tempfile.TemporaryDirectory(dir=ROOT/'tmp') as tmp:
        root=Path(tmp)
        for file in ('OS.BIN','SHELL.BIN'):
            shutil.copyfile(BIN/file,root/file)
        for folder in ('','BIN','ARCADE/TEST','BAD','MISSING'):
            dest=root/folder
            dest.mkdir(parents=True,exist_ok=True)
            for game in GAMES:
                shutil.copyfile(BIN/(game+'.ZE'),dest/(game+'.ZE'))
                dat=game+'.DAT'
                if folder=='BAD':
                    (dest/dat).write_bytes(b'OLD!')
                elif folder!='MISSING':
                    shutil.copyfile(BIN/dat,dest/dat)
        cf=build(str(root),None)
    m=Machine(rom=read_rom(),cf_image=cf)
    s=ScriptedBackend()
    m.set_serial_backend(s)
    try:
        m.run_ticks(14000000)
        m.enable_flat_ram()
        for prefix in ('/MISSING/','/BAD/','','/BIN/','/ARCADE/TEST/','ARCADE/TEST/','cd'):
            if prefix=='cd':
                s.push_line('CD /ARCADE/TEST')
                m.run_ticks(5000000)
            for game,(offset,color) in GAMES.items():
                path=('' if prefix=='cd' else prefix)+game+'.ZE'
                old=len(s.text())
                command='RUN '+path
                if prefix=='ARCADE/TEST/':
                    command='run  '+path.lower()
                s.push_line(command)
                if prefix in ('/MISSING/','/BAD/'):
                    m.run_ticks(85000000)
                    result=s.text()[old:]
                    expected='Cannot open ' if prefix=='/MISSING/' else 'Wrong or unreadable '
                    assert expected+prefix+game+'.DAT' in result,result
                    assert not m.gpu.mode_active
                else:
                    for _ in range(100):
                        m.run_ticks(6000000)
                        gpu=m.gpu
                        if gpu.mode_active and gpu.pages[gpu.page_active][offset]==color:
                            break
                        if 'RUN error' in s.text()[old:]:break
                    assert gpu.mode_active and gpu.pages[gpu.page_active][offset]==color,s.text()[-220:]
                    assert not gpu.fifo_error
                    s.push(b'q')
                    m.run_ticks(15000000)
                    assert not gpu.mode_active and 'RUN error' not in s.text()[old:],s.text()[-220:]
                print('OK',command,flush=True)
    finally:
        m.close()

if __name__=='__main__':
    check()
