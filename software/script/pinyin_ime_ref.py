#!/usr/bin/env python3
"""Minimal Pinyin IME reference implementation + golden tests.

This is the *algorithm* reference (host-side) for the Z80 keyboard pinyin IME:
  - a small curated syllable->candidate table (characters, GB2312-encodable)
  - a state machine: letters build a pinyin buffer; SPACE commits (greedy
    longest-match syllable segmentation, first candidate each); digit 1-9
    selects the n-th candidate of the exact current syllable; backspace edits.
  - committed output is a byte string of GB2312 codes (what the editor stores).

The Z80 port must reproduce `IME.type()` byte-for-byte; the `TEST_CASES` below
are the golden vectors.  Full-dictionary pinyin later means swapping TABLE for
a TF-card table of the same shape.
"""
import sys


# syllable -> candidate characters (ordered by rough frequency)
_SMALL_TABLE = {
    "ni": "你尼泥拟逆", "hao": "好号浩郝毫", "zhong": "中种重钟终众",
    "wen": "文闻问温稳", "wo": "我握窝卧", "xi": "喜希西习系昔",
    "huan": "欢换环还缓患", "shi": "是时十事使世市实", "de": "的得地德",
    "ma": "妈马吗码骂", "ba": "八把爸吧拔", "da": "大达打答",
    "tian": "天田甜填添", "qi": "起其气七期启", "yu": "与于语雨鱼玉",
    "xue": "学雪血靴", "shui": "水睡税谁", "gong": "工公共同功",
    "zuo": "做作坐左", "kan": "看刊砍", "shu": "输书数树梳",
    "ji": "机几记计级即", "suan": "算酸蒜", "dian": "电点店典",
    "nao": "脑闹恼", "ren": "人认任仁", "you": "有又由友右",
    "ge": "个各格歌", "le": "了乐", "bu": "不布步部", "zai": "在再载",
    "hui": "会回汇恢", "jia": "家加假价", "guo": "国过果锅",
    "mei": "没每美妹", "zi": "子字自资", "che": "车扯", "chi": "吃尺池迟",
    "fan": "饭反凡范", "ai": "爱矮挨", "xiao": "小笑校肖", "xin": "心新信辛",
    "nian": "年念", "yue": "月越约", "ri": "日", "zhang": "张章长掌",
    "li": "里力立李理", "liang": "两亮量良", "ru": "入如乳", "fa": "法发罚",
    "mu": "木目母幕", "chang": "长常场厂",
}

# Prefer the full generated dictionary (all GB2312 syllables); fall back to the
# small curated table above if pinyin_dict.py is absent.
try:
    from pinyin_dict import TABLE  # type: ignore
except Exception:  # pragma: no cover
    TABLE = _SMALL_TABLE
MAXSYL = max(len(k) for k in TABLE)


def gb(ch):
    return ch.encode("gb2312")


class PinyinIME:
    def __init__(self):
        self.buf = ""
        self.out = bytearray()     # committed GB2312 bytes
        self.chars = []            # committed characters (for display/assert)
        self.cands = []            # current candidate chars for exact syllable

    def _exact(self):
        return list(TABLE.get(self.buf, ""))

    def _segment(self, s):
        """Greedy longest-match split of s into known syllables; None if fails."""
        res = []
        i = 0
        while i < len(s):
            for L in range(min(MAXSYL, len(s) - i), 0, -1):
                if s[i:i + L] in TABLE:
                    res.append(s[i:i + L])
                    i += L
                    break
            else:
                return None
        return res

    def _commit_chars(self, chars):
        for ch in chars:
            self.out += gb(ch)
            self.chars.append(ch)

    def feed(self, key):
        if "a" <= key <= "z":
            self.buf += key
            self.cands = self._exact()
            return ("buffer", self.buf, self.cands)
        if key == " ":
            if not self.buf:
                return ("ignore",)
            if self.buf in TABLE:
                ch = TABLE[self.buf][0]
                self._commit_chars([ch])
                self.buf = ""
                self.cands = []
                return ("commit", ch)
            segs = self._segment(self.buf)
            if segs:
                chs = [TABLE[s][0] for s in segs]
                self._commit_chars(chs)
                self.buf = ""
                self.cands = []
                return ("commit", "".join(chs))
            self.buf = ""
            self.cands = []
            return ("reject",)
        if "1" <= key <= "9":
            idx = int(key) - 1
            cands = self._exact()
            if idx < len(cands):
                ch = cands[idx]
                self._commit_chars([ch])
                self.buf = ""
                self.cands = []
                return ("select", ch)
            return ("ignore",)
        if key == "\b":
            self.buf = self.buf[:-1]
            self.cands = self._exact()
            return ("backspace", self.buf)
        return ("ignore",)

    def type(self, keys):
        for k in keys:
            self.feed(k)
        return self


# ---- golden test cases: keys -> expected committed characters --------------
TEST_CASES = [
    ("ni space hao space",        "你好"),
    ("nihao space",               "你好"),            # greedy segmentation
    ("zhongwen space",            "中文"),
    ("woxihuanni space",          "我喜欢你"),
    ("shu ru fa space",           "输入法"),
    ("dian nao space",            "电脑"),
    ("zhong wen shu ru fa space", "中文输入法"),
    ("shi2",                      "时"),              # 2nd candidate of "shi"
    ("hao1",                      "好"),
    ("nih\b space",               "你"),              # backspace then commit
    ("zzz space",                 ""),                # unknown -> nothing
    ("ni",                        ""),                # incomplete, no commit
]


def run_tests():
    ok = 0
    for spec, want in TEST_CASES:
        keys = []
        for tok in spec.split(" "):
            if tok == "space":
                keys.append(" ")
            elif tok == "\\b" or tok == "h\b":
                # handle literal backspace marker inside token (e.g. "nih\b")
                if tok == "\\b":
                    keys.append("\b")
                else:
                    keys.extend(list(tok.replace("\b", "")) + ["\b"])
            else:
                keys.extend(list(tok))
        ime = PinyinIME().type(keys)
        got = "".join(ime.chars)
        status = "OK " if got == want else "FAIL"
        if got == want:
            ok += 1
        print(f"  {status} {spec!r:32} -> {got!r:10} (want {want!r})")
    # table sanity: every candidate must encode in GB2312
    for syl, chars in TABLE.items():
        for ch in chars:
            gb(ch)  # raises if not GB2312
    print(f"\n{ok}/{len(TEST_CASES)} cases passed; {len(TABLE)} syllables "
          f"({sum(len(v) for v in TABLE.values())} chars)")
    if ok != len(TEST_CASES):
        raise SystemExit(1)
    print("pinyin_ime_ref: ALL PASS")


if __name__ == "__main__":
    run_tests()
