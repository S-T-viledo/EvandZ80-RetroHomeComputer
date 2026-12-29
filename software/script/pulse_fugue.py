"""Three Windows, original three-part fugue in D minor for PULSE.
Each row is one 4/4 bar. Columns are upper, middle and bass.
One token per eighth. A dash sustains, a dot rests, an empty part rests.
"""
from pathlib import Path

SCORE = """
# Exposition. The subject leaps a fifth, then curls around the leading tone.
D5 A5 F5 E5 D5 C#5 D5 E5 | |
F5 A5 G5 F5 E5 D5 C#5 A4 | |
C5 - A4 B4 C5 B4 C5 D5 | A4 E5 C5 B4 A4 G#4 A4 B4 |
E5 G5 F5 E5 D5 C5 B4 G#4 | C5 E5 D5 C5 B4 A4 G#4 E4 |
A4 - D5 C5 Bb4 A4 Bb4 C5 | F4 - A4 G4 F4 E4 F4 G4 | D3 A3 F3 E3 D3 C#3 D3 E3
D5 F5 E5 D5 C#5 B4 A4 G4 | A4 - Bb4 A4 G4 F4 E4 C#4 | F3 A3 G3 F3 E3 D3 C#3 A3
# Episode, sequences in thirds passing from pair to pair.
F4 A4 D5 C5 Bb4 - G4 Bb4 | D4 F4 A4 G4 F4 - D4 F4 | D3 - F3 - G3 Bb3 G3 E3
A4 C5 F5 E5 D5 - Bb4 D5 | F4 A4 C5 Bb4 A4 - F4 A4 | F3 - A3 - Bb3 D4 Bb3 G3
C5 - A4 C5 Bb4 A4 G4 F4 | E4 G4 C5 Bb4 G4 F4 E4 D4 | C4 - F3 - G3 - C3 -
E4 G4 C5 Bb4 A4 - G4 - | C4 E4 G4 E4 F4 - E4 - | C3 - E3 - F3 A3 C4 Bb3
# Relative major, entry in the middle, then the bass answers.
A4 - C5 Bb4 A4 G4 A4 Bb4 | F4 C5 A4 G4 F4 E4 F4 G4 | F3 - F3 G3 A3 C4 A3 G3
C5 F5 D5 C5 Bb4 A4 G4 E4 | A4 C5 Bb4 A4 G4 F4 E4 C4 | F3 A3 Bb3 F3 C4 - C3 -
G4 C5 E5 D5 C5 B4 C5 D5 | E4 - G4 F4 E4 D4 E4 F4 | C3 G3 E3 D3 C3 B3 C4 D4
E5 G5 F5 E5 D5 C5 B4 G4 | C5 - D5 C5 B4 A4 G4 E4 | E4 G4 F4 E4 D4 C4 B3 G3
A4 C5 F5 E5 D5 C5 Bb4 A4 | F4 - A4 G4 F4 E4 D4 C4 | F3 A3 D4 C4 Bb3 - G3 F3
G4 Bb4 E5 D5 C5 Bb4 A4 G4 | E4 - G4 F4 E4 D4 C4 Bb3 | E3 G3 C4 Bb3 A3 - F3 E3
# Inverted subject against a moving bass.
A5 D5 F5 G5 A5 Bb5 A5 G5 | F4 - A4 Bb4 C5 D5 C5 Bb4 | D3 F3 D3 G3 F3 Bb3 F3 G3
F5 D5 E5 F5 G5 A5 Bb5 D5 | A4 F4 G4 A4 Bb4 C5 D5 F4 | D3 - C3 - Bb3 A3 G3 F3
E5 - C5 D5 E5 F5 E5 D5 | C5 F4 A4 Bb4 C5 D5 C5 Bb4 | C4 A3 F3 G3 A3 Bb3 A3 G3
C5 A4 Bb4 C5 D5 E5 F5 A4 | A4 F4 G4 A4 Bb4 C5 D5 F4 | F3 D3 E3 F3 G3 A3 Bb3 D3
Bb4 D5 G5 F5 E5 D5 C#5 B4 | G4 Bb4 D5 C5 Bb4 A4 G4 F4 | G3 - Bb3 A3 G3 F3 E3 D3
C#5 E5 A5 G5 F5 E5 D5 C#5 | E4 G4 C#5 Bb4 A4 G4 F4 E4 | A3 - A3 G3 F3 E3 D3 A3
# Stretto at one bar. Voice two enters before voice one finishes.
D5 A5 F5 E5 D5 C#5 D5 E5 | F4 - A4 G4 F4 E4 F4 G4 | D3 - D4 C4 Bb3 A3 G3 E3
F5 A5 G5 F5 E5 D5 C#5 A4 | D4 A4 F4 E4 D4 C#4 D4 E4 | D3 F3 Bb3 A3 G3 A3 F3 E3
D5 F5 E5 D5 C#5 B4 A4 G4 | F4 A4 G4 F4 E4 D4 C#4 A3 | D3 A3 F3 E3 D3 C#3 D3 E3
A4 C5 Bb4 A4 G4 F4 E4 C#4 | D4 F4 E4 D4 C#4 B3 A3 G3 | F3 A3 G3 F3 E3 D3 C#3 A3
# Dominant pedal, return, and a major third on the final chord.
F4 A4 D5 C5 Bb4 A4 G4 F4 | D4 F4 A4 G4 F4 E4 D4 C4 | A3 - - - A3 - - -
E4 G4 C#5 B4 A4 G4 F4 E4 | C#4 E4 A4 G4 F4 E4 D4 C#4 | A3 - - - A3 - - -
D5 A5 F5 E5 D5 C#5 D5 E5 | F4 - A4 G4 F4 E4 F4 G4 | D3 - D4 C4 Bb3 A3 G3 E3
F5 A5 G5 F5 E5 D5 C#5 A4 | A4 F5 E5 D5 C#5 B4 A4 G4 | F3 D3 G3 D3 A3 - A3 -
Bb4 D5 G5 F5 E5 D5 C#5 E5 | G4 Bb4 D5 C5 Bb4 A4 G4 A4 | G3 - Bb3 G3 A3 - A3 -
D5 - - - - - . . | F#4 - - - - - . . | D3 - - - - - . .
"""


def score():
    result = bytearray()
    for row in SCORE.splitlines():
        if not row or row.startswith('#'):
            continue
        voices = row.split('|')
        assert len(voices) == 3
        for part in voices:
            tokens = part.split() or ['.'] * 8
            assert len(tokens) == 8
            n = 0
            for t in tokens:
                if t == '.':
                    n = 0
                elif t != '-':
                    n = 1 + 12*(int(t[-1])-3) + dict(C=0,D=2,E=4,F=5,G=7,A=9,B=11)[t[0]]
                    n += t.count('#') - t.count('b')
                    assert 1 <= n <= 48
                result.append(n)
    assert len(result) == 32*24
    return result


def project():
    data = bytearray(8224)
    data[:6] = b'PLS\x02' + bytes([108,32])
    data[6:9] = bytes([2,0,1])
    data[14:22] = bytes([9,7,10,9,9,9,9,9])
    for i,n in enumerate(score()):
        offset = 32 + 128*(i//24) + 2*(i%24)
        data[offset:offset+2] = bytes([n,n])
    check = 0
    for value in data[:30]+data[32:]:
        check = ((check << 5)+(check >> 11)+value) & 65535
    data[30:32] = check.to_bytes(2,'little')
    return data


if __name__ == '__main__':
    (Path(__file__).resolve().parents[1]/'src/app/pulse/PULSE99.PLS').write_bytes(project())
