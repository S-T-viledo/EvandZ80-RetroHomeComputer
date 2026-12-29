import re, sys

SRC = r'd:\evand\desktop\wizard\wizard.asm'
OUT = r'd:\evand\desktop\wizard\wizard_rebuilt.prg'

# ---- opcode table (same as generator) ----
OPS = {}
def op(o, m, mode): OPS[o] = (m, mode)
for o, m, mode in [
 (0x00,'BRK','imp'),(0x01,'ORA','idx'),(0x05,'ORA','zp'),(0x06,'ASL','zp'),(0x08,'PHP','imp'),
 (0x09,'ORA','imm'),(0x0A,'ASL','acc'),(0x0D,'ORA','abs'),(0x0E,'ASL','abs'),(0x10,'BPL','rel'),
 (0x11,'ORA','idy'),(0x15,'ORA','zpx'),(0x16,'ASL','zpx'),(0x18,'CLC','imp'),(0x19,'ORA','absy'),
 (0x1D,'ORA','absx'),(0x1E,'ASL','absx'),(0x20,'JSR','abs'),(0x21,'AND','idx'),(0x24,'BIT','zp'),
 (0x25,'AND','zp'),(0x26,'ROL','zp'),(0x28,'PLP','imp'),(0x29,'AND','imm'),(0x2A,'ROL','acc'),
 (0x2C,'BIT','abs'),(0x2D,'AND','abs'),(0x2E,'ROL','abs'),(0x30,'BMI','rel'),(0x31,'AND','idy'),
 (0x35,'AND','zpx'),(0x36,'ROL','zpx'),(0x38,'SEC','imp'),(0x39,'AND','absy'),(0x3D,'AND','absx'),
 (0x3E,'ROL','absx'),(0x40,'RTI','imp'),(0x41,'EOR','idx'),(0x45,'EOR','zp'),(0x46,'LSR','zp'),
 (0x48,'PHA','imp'),(0x49,'EOR','imm'),(0x4A,'LSR','acc'),(0x4C,'JMP','abs'),(0x4D,'EOR','abs'),
 (0x4E,'LSR','abs'),(0x50,'BVC','rel'),(0x51,'EOR','idy'),(0x55,'EOR','zpx'),(0x56,'LSR','zpx'),
 (0x58,'CLI','imp'),(0x59,'EOR','absy'),(0x5D,'EOR','absx'),(0x5E,'LSR','absx'),(0x60,'RTS','imp'),
 (0x61,'ADC','idx'),(0x65,'ADC','zp'),(0x66,'ROR','zp'),(0x68,'PLA','imp'),(0x69,'ADC','imm'),
 (0x6A,'ROR','acc'),(0x6C,'JMP','ind'),(0x6D,'ADC','abs'),(0x6E,'ROR','abs'),(0x70,'BVS','rel'),
 (0x71,'ADC','idy'),(0x75,'ADC','zpx'),(0x76,'ROR','zpx'),(0x78,'SEI','imp'),(0x79,'ADC','absy'),
 (0x7D,'ADC','absx'),(0x7E,'ROR','absx'),(0x81,'STA','idx'),(0x84,'STY','zp'),(0x85,'STA','zp'),
 (0x86,'STX','zp'),(0x88,'DEY','imp'),(0x8A,'TXA','imp'),(0x8C,'STY','abs'),(0x8D,'STA','abs'),
 (0x8E,'STX','abs'),(0x90,'BCC','rel'),(0x91,'STA','idy'),(0x94,'STY','zpx'),(0x95,'STA','zpx'),
 (0x96,'STX','zpy'),(0x98,'TYA','imp'),(0x99,'STA','absy'),(0x9A,'TXS','imp'),(0x9D,'STA','absx'),
 (0xA0,'LDY','imm'),(0xA1,'LDA','idx'),(0xA2,'LDX','imm'),(0xA4,'LDY','zp'),(0xA5,'LDA','zp'),
 (0xA6,'LDX','zp'),(0xA8,'TAY','imp'),(0xA9,'LDA','imm'),(0xAA,'TAX','imp'),(0xAC,'LDY','abs'),
 (0xAD,'LDA','abs'),(0xAE,'LDX','abs'),(0xB0,'BCS','rel'),(0xB1,'LDA','idy'),(0xB4,'LDY','zpx'),
 (0xB5,'LDA','zpx'),(0xB6,'LDX','zpy'),(0xB8,'CLV','imp'),(0xB9,'LDA','absy'),(0xBA,'TSX','imp'),
 (0xBC,'LDY','absx'),(0xBD,'LDA','absx'),(0xBE,'LDX','absy'),(0xC0,'CPY','imm'),(0xC1,'CMP','idx'),
 (0xC4,'CPY','zp'),(0xC5,'CMP','zp'),(0xC6,'DEC','zp'),(0xC8,'INY','imp'),(0xC9,'CMP','imm'),
 (0xCA,'DEX','imp'),(0xCC,'CPY','abs'),(0xCD,'CMP','abs'),(0xCE,'DEC','abs'),(0xD0,'BNE','rel'),
 (0xD1,'CMP','idy'),(0xD5,'CMP','zpx'),(0xD6,'DEC','zpx'),(0xD8,'CLD','imp'),(0xD9,'CMP','absy'),
 (0xDD,'CMP','absx'),(0xDE,'DEC','absx'),(0xE0,'CPX','imm'),(0xE1,'SBC','idx'),(0xE4,'CPX','zp'),
 (0xE5,'SBC','zp'),(0xE6,'INC','zp'),(0xE8,'INX','imp'),(0xE9,'SBC','imm'),(0xEA,'NOP','imp'),
 (0xEC,'CPX','abs'),(0xED,'SBC','abs'),(0xEE,'INC','abs'),(0xF0,'BEQ','rel'),(0xF1,'SBC','idy'),
 (0xF5,'SBC','zpx'),(0xF6,'INC','zpx'),(0xF8,'SED','imp'),(0xF9,'SBC','absy'),(0xFD,'SBC','absx'),
 (0xFE,'INC','absx'),
]:
    op(o, m, mode)

ENC = {}
for o, (mn, mode) in OPS.items(): ENC[(mn, mode)] = o
IMP = {mn for mn, md in OPS.values() if md == 'imp'}
ACC = {mn for mn, md in OPS.values() if md == 'acc'}
BR = {'BPL','BMI','BCC','BCS','BVC','BVS','BNE','BEQ'}

def expr(s, labels):
    s = s.strip()
    if s in labels: return labels[s]
    if s.startswith('$'): return int(s[1:], 16)
    if s.lower().startswith('0x'): return int(s, 16)
    return int(s, 10)

def val_bytes(mode, v):
    if mode in ('abs','absx','absy','ind'): return [v & 0xFF, (v >> 8) & 0xFF]
    return [v & 0xFF]

def parse_op(mn, s, labels):
    """return (mode, [bytes]) for non-branch/jsr/jmp instructions"""
    s = s.strip()
    if s.startswith('#'):
        return ('imm', [expr(s[1:], labels) & 0xFF])
    if s.startswith('('):
        if '),' in s:
            return ('idy', val_bytes('zp', expr(s[1:s.index('),')], labels)))
        if ',x)' in s:
            return ('idx', val_bytes('zp', expr(s[1:s.index(',x)')], labels)))
        return ('ind', val_bytes('ind', expr(s[1:s.index(')')], labels)))
    idx = ''
    low = s.lower()
    if low.endswith(',x'): idx = 'x'; s = s[:-2]
    elif low.endswith(',y'): idx = 'y'; s = s[:-2]
    v = expr(s, labels)
    if idx == 'x':
        mode = 'zpx' if (v < 0x100 and (mn, 'zpx') in ENC) else 'absx'
    elif idx == 'y':
        mode = 'zpy' if (v < 0x100 and (mn, 'zpy') in ENC) else 'absy'
    else:
        mode = 'zp' if (v < 0x100 and (mn, 'zp') in ENC) else 'abs'
    return (mode, val_bytes(mode, v))

def assemble(mn, opstr, labels, pc):
    """return list of bytes for one instruction"""
    mn = mn.upper()
    opstr = opstr.strip()
    if mn in BR:
        tgt = expr(opstr, labels)
        off = tgt - (pc + 2)
        if not (-128 <= off <= 127): raise ValueError(f'branch out of range {mn} ${pc:04X}->${tgt:04X}')
        return [ENC[(mn, 'rel')], off & 0xFF]
    if mn == 'JSR':
        v = expr(opstr, labels); return [0x20, v & 0xFF, (v >> 8) & 0xFF]
    if mn == 'JMP':
        if opstr.startswith('('):
            v = expr(opstr[1:-1], labels); return [0x6C, v & 0xFF, (v >> 8) & 0xFF]
        v = expr(opstr, labels); return [0x4C, v & 0xFF, (v >> 8) & 0xFF]
    if opstr == '':
        return [ENC[(mn, 'imp')]]
    if opstr.lower() == 'a' and mn in ACC:
        return [ENC[(mn, 'acc')]]
    mode, bs = parse_op(mn, opstr, labels)
    return [ENC[(mn, mode)]] + bs

def instr_len(mn, opstr):
    mn = mn.upper(); opstr = opstr.strip()
    if mn in BR: return 2
    if mn in ('JSR','JMP'): return 3
    if opstr == '': return 1
    if opstr.lower() == 'a': return 1
    mode, _ = parse_op(mn, opstr, {})
    return 1 + len(val_bytes(mode, 0))

# ---- read lines ----
raw = open(SRC, encoding='utf-8').read().splitlines()

def strip_comment(line):
    i = line.find(';')
    return line if i < 0 else line[:i]

# ---- pass 1: labels ----
labels = {}
pc = 0
parsed = []
for line in raw:
    code_part = strip_comment(line).rstrip()
    if not code_part.strip():
        parsed.append(('blank', None)); continue
    s = code_part.strip()
    m = re.match(r'^\*\s*=\s*(\S+)', s)
    if m:
        pc = expr(m.group(1), {}); parsed.append(('origin', pc)); continue
    m = re.match(r'^([A-Za-z_][A-Za-z0-9_]*)\s*:\s*$', s)
    if m:
        labels[m.group(1)] = pc; parsed.append(('label', m.group(1))); continue
    m = re.match(r'^([A-Za-z_][A-Za-z0-9_]*)\s*:\s+(.+)$', s)
    if m:
        labels[m.group(1)] = pc; parsed.append(('label', m.group(1)))
        s = m.group(2)
    if s.startswith('.byte'):
        vals = [expr(x, labels) for x in s[5:].split(',')]
        parsed.append(('bytes', vals)); pc += len(vals); continue
    if s.startswith('.word'):
        vals = [expr(x, labels) for x in s[5:].split(',')]
        b = []
        for v in vals: b += [v & 0xFF, (v >> 8) & 0xFF]
        parsed.append(('bytes', b)); pc += len(b); continue
    if s.startswith('.text'):
        m = re.match(r'^\.text\s+"((?:[^"\\]|\\.)*)"', s)
        st = m.group(1).replace('\\$', '$').replace('\\"', '"').replace('\\\\', '\\')
        b = [ord(c) for c in st]
        parsed.append(('bytes', b)); pc += len(b); continue
    m = re.match(r'^([A-Za-z]{3})\s*(.*)$', s)
    if m:
        mn, operand = m.group(1), m.group(2).strip()
        parsed.append(('instr', (mn, operand))); pc += instr_len(mn, operand); continue
    raise ValueError(f'cannot parse: {line!r}')

print('pass1 done: pc =', hex(pc), 'labels =', len(labels))

# ---- pass 2: emit ----
out = bytearray()
pc = 0
for kind, data in parsed:
    if kind == 'origin': pc = data; continue
    if kind == 'label': continue
    if kind == 'bytes':
        for v in data: out.append(v & 0xFF)
        pc += len(data); continue
    if kind == 'instr':
        mn, operand = data
        bs = assemble(mn, operand, labels, pc)
        for v in bs: out.append(v & 0xFF)
        pc += len(bs); continue
    if kind == 'blank': continue

prg = bytes([0x01, 0x08]) + bytes(out)
open(OUT, 'wb').write(prg)
print('pass2 done: wrote', OUT, len(prg), 'bytes; end pc =', hex(pc))