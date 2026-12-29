"""One-shot migration: reorganise z80-os sources into the self-hosted
software/ tree with FAT 8.3 names and relative includes that resolve the same
way both under software/ and at the CF root.

Run from anywhere:  python software/script/migrate_from_z80os.py
Idempotent: overwrites the copied files it owns.
"""
import re, shutil
from pathlib import Path

REPO = Path(r"D:\evand\Documents\someSourceCode\8-bits")
Z = REPO / "z80-os"
SW = REPO / "software"

ALIAS = {
    # common headers / shared asm
    'abi.inc': 'ABI.INC', 'hw.inc': 'HW.INC', 'errors.inc': 'ERRORS.INC',
    'formats.inc': 'FORMATS.INC', 'u32.asm': 'U32.ASM',
    'cf_pio.asm': 'CFPIO.ASM', 'cf_pio_write.asm': 'CFWRITE.ASM',
    'sio_core.asm': 'SIOCORE.ASM', 'sio_format.asm': 'SIOFMT.ASM',
    'gamelib.asm': 'GAMELIB.ASM',
    # kernel
    'kernel.asm': 'KERNEL.ASM', 'app_exec.asm': 'APP_EXEC.ASM',
    'console.asm': 'CONSOLE.ASM', 'gpu.asm': 'GPU.ASM',
    'gpu_gfx.asm': 'GPU_GFX.ASM', 'interrupts.asm': 'IRQ.ASM',
    'keyboard.asm': 'KEYBOARD.ASM', 'shell.asm': 'SHELL.ASM',
    'shell_loader.asm': 'SHLD.ASM', 'syscall.asm': 'SYSCALL.ASM',
    'cf_write_diag.asm': 'CFDIAG.ASM',
    'state.inc': 'STATE.INC', 'fat16.asm': 'FAT16.ASM', 'core.asm': 'CORE.ASM',
    'allocate.asm': 'ALLOCATE.ASM', 'dir.asm': 'DIR.ASM', 'path.asm': 'PATH.ASM',
    'file.asm': 'FILE.ASM', 'mutate.asm': 'MUTATE.ASM', 'write.asm': 'WRITE.ASM',
    # compiler includes
    'stream_io.inc': 'IO.INC', 'front_line.inc': 'LINE.INC',
    'front_lex.inc': 'LEX.INC', 'front_expr.inc': 'EXPR.INC',
    'front_math.inc': 'MATH.INC', 'front_symbols.inc': 'FRSYM.INC',
    'asm_symbols.inc': 'SYMBOLS.INC', 'asm_encode.inc': 'ENCODE.INC',
    'asm_instructions.inc': 'INSN.INC', 'asm_operands.inc': 'OPERAND.INC',
    'asm_indexed.inc': 'INDEXED.INC', 'asm_tables.inc': 'TABLES.INC',
    'asm_source.inc': 'SOURCE.INC', 'asm_directives.inc': 'DIRECT.INC',
    'obj_expr.inc': 'OBJEXPR.INC', 'obj_write.inc': 'OBJWRITE.INC',
    'link_list.inc': 'LNKLIST.INC', 'link_symbols.inc': 'LNKSYM.INC',
    'link_object.inc': 'LNKOBJ.INC', 'link_replay.inc': 'LNKREPL.INC',
    'errmsg.inc': 'ERRMSG.INC', 'c80type.inc': 'C80TYPE.INC',
    'c80extra.inc': 'C80EXTRA.INC', 'c80float.inc': 'C80FLOAT.INC',
    'c80pp.inc': 'C80PP.INC', 'c80abi.inc': 'C80ABI.INC',
    'c80.asm': 'C80.ASM', 'c80x.asm': 'C80X.ASM', 'asm.asm': 'ASM.ASM',
    'link.asm': 'LINK.ASM', 'front.asm': 'FRONT.ASM', 'stream.asm': 'STREAM.ASM',
    'hello.asm': 'HELLO.ASM',
}


def dest_name(src_name):
    low = src_name.lower()
    if low in ALIAS:
        return ALIAS[low]
    stem, _, ext = src_name.partition('.')
    if len(stem) <= 8 and len(ext) <= 3:
        return src_name.upper()
    raise ValueError(f'no 8.3 alias for {src_name}')


def rewrite_includes(text, dest_dir):
    """Rewrite include operands to absolute CF paths. The kernel file-open path
    resolver does not implement '..', so cross-directory includes must be
    absolute exactly as the original CFCONTENT tree did."""
    rel = dest_dir.relative_to(SW).as_posix().upper()

    def repl(m):
        raw = m.group(2).replace('\\', '/')
        base = raw.rsplit('/', 1)[-1].lower()
        if 'fat16/' in raw.lower():
            target = '/SRC/KERNEL/FAT16/' + dest_name(base)
        elif 'common/' in raw.lower():
            target = '/SRC/COMMON/' + dest_name(base)
        else:
            target = '/' + rel + '/' + dest_name(base)
        return m.group(1) + target + m.group(3)
    return re.sub(r'(?im)^(\s*include\s+")([^"]+)("[^\n]*)$', repl, text)


def copy(src, dest_dir, name=None):
    dest_dir.mkdir(parents=True, exist_ok=True)
    if not src.is_file():
        return None
    name = name or dest_name(src.name)
    text = src.read_text(encoding='utf-8', errors='replace')
    text = rewrite_includes(text, dest_dir)
    out = dest_dir / name
    out.write_text(text, encoding='ascii', errors='replace', newline='\n')
    return out


def raw(src, dest_dir):
    dest_dir.mkdir(parents=True, exist_ok=True)
    if src.is_file():
        shutil.copyfile(src, dest_dir / src.name)


def main():
    for d in ('bin', 'src/common', 'src/kernel/FAT16', 'src/app/compiler',
              'src/app/hello', 'src/app/template', 'src/app/legacy',
              'lib80/include', 'lib80/src', 'lib80/asm', 'doc', 'sh', 'script'):
        (SW / d).mkdir(parents=True, exist_ok=True)

    # --- shared contract + shared asm ---
    for n in ('abi.inc', 'hw.inc', 'errors.inc', 'formats.inc', 'u32.asm',
              'cf_pio.asm', 'cf_pio_write.asm', 'sio_core.asm', 'sio_format.asm',
              'gamelib.asm'):
        copy(Z / 'common' / n, SW / 'src/common')

    # --- kernel + shell ---
    for pattern in ('*.asm', '*.inc'):
        for p in (Z / 'kernel/src').rglob(pattern):
            rel = p.relative_to(Z / 'kernel/src')
            d = SW / 'src/kernel' / rel.parent
            copy(p, d)
    for n in ('state.inc',):
        pass

    # --- compiler ---
    for p in (Z / 'CFCONTENT/SRC/NATIVE').glob('*'):
        if p.suffix.upper() in ('.ASM', '.INC'):
            copy(p, SW / 'src/app/compiler')
    for n in ('ASM1.LST', 'ASM2.LST', 'LINK1.LST', 'LINK2.LST',
              'C80.LST', 'C80X.LST', 'C80T.LST'):
        src = Z / 'CFCONTENT/SRC/NATIVE' / n
        if src.is_file():
            shutil.copyfile(src, SW / 'src/app/compiler' / n)

    # --- active apps are new lib80 programs; the old asm hello is legacy ---
    for n in ('HELLO.ASM', 'HELLO.LST'):
        s = Z / 'CFCONTENT/SRC/APPS' / n
        if s.is_file():
            raw(s, SW / 'src/app/legacy/HELLO')

    dino = Z / 'apps/build/native/dino/cf/SRC/C80/DINO'
    if dino.is_dir():
        for p in dino.iterdir(): raw(p, SW / 'src/app/legacy/DINO')
    sky = Z / 'apps/build/native/sky/cf/SRC/C80/SKY'
    if sky.is_dir():
        for p in sky.iterdir(): raw(p, SW / 'src/app/legacy/SKY')
    gfx = Z / 'apps/build/native/c80_clib/cf/SRC/C80/GFXDEMO'
    if gfx.is_dir():
        for p in gfx.iterdir(): raw(p, SW / 'src/app/legacy/GFXDEMO')
    calc = Z / 'CFCONTENT/SRC/APPS/CALC/CALC'
    if calc.is_dir():
        for p in calc.iterdir(): raw(p, SW / 'src/app/legacy/CALC')
    calclib = Z / 'CFCONTENT/SRC/APPS/CALC/LIB'
    if calclib.is_dir():
        for p in calclib.iterdir(): raw(p, SW / 'src/app/legacy/CALC/LIB')
    for p in ('edit.c', 'editdoc.inc'):
        raw(Z / 'apps/src' / p, SW / 'src/app/legacy/EDIT')

    # --- legacy: remaining CF app asm + older apps/src asm ---
    legacy = SW / 'src/app/legacy'
    for n in ('MAZE', 'MOUSE', 'NICDIAG', 'PACMAN', 'SNAKE', 'SUDOKU'):
        for ext in ('.ASM', '.LST'):
            s = Z / 'CFCONTENT/SRC/APPS' / (n + ext)
            if s.is_file():
                (legacy / n).mkdir(parents=True, exist_ok=True)
                shutil.copyfile(s, legacy / n / (n + ext))
    for n in ('basic', 'mario', 'mouse', 'nicphy', 'nicreg', 'nictcp', 'nicudp',
              'transfer', 'raydemo', 'fltest', 'cjkcf', 'cjkdemo', 'edcjk'):
        for ext in ('.asm', '.c'):
            s = Z / 'apps/src' / (n + ext)
            if s.is_file():
                d = legacy / n.upper()
                d.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(s, d / s.name)

    # --- binaries ---
    for p in (Z / 'apps/bin').glob('*.ZE'):
        shutil.copyfile(p, SW / 'bin' / p.name)
    for n in ('OS.BIN', 'SHELL.BIN'):
        shutil.copyfile(Z / 'kernel/bin' / n, SW / 'bin' / n)

    # --- kernel / shell link manifests ---
    for n in ('OS.LST', 'SHELL.LST'):
        s = Z / 'CFCONTENT/KERNEL' / n
        if s.is_file(): shutil.copyfile(s, SW / 'src/kernel' / n)

    print('migration done')
    for sub in ('src/common', 'src/kernel', 'src/app/compiler', 'src/app/hello',
                'src/app/legacy', 'bin'):
        n = len([p for p in (SW / sub).rglob('*') if p.is_file()])
        print(f'  {sub}: {n} files')


if __name__ == '__main__':
    main()
