#!/usr/bin/env python3
"""Build the full Pinyin->GB2312 candidate table used by the on-Z80 IME.

Output: software/script/pinyin_dict.py  ->  TABLE = { syllable: "chars..." }

Design:
  * Enumerate every GB2312 hanzi (level 1+2, 6763 chars).
  * Readings via pypinyin (heteronym=True, Style.NORMAL -> ascii, u:->v).
  * Candidates per syllable ordered by:
      1) the curated PRIORITY prefix (keeps the classic first-candidates, so
         existing golden tests / muscle memory still hold),
      2) a small built-in common-character boost,
      3) corpus frequency (the bundled novel), then GB2312 level-1-first, code.
  * Cap candidates per syllable (CAP) to bound code size while covering the
    common characters a typist actually needs.

Requires pypinyin (installed into tmp/pylibs by _get_pypinyin.py).
"""
import sys
from pathlib import Path
from collections import defaultdict, Counter

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.path.insert(0, str(REPO / "tmp" / "pylibs"))
from pypinyin import pinyin, Style  # noqa: E402

OUT = HERE / "pinyin_dict.py"
NOVEL = REPO / "Tang-nano-20k(FPGA gpu)" / "assets" / "《百年孤独》作者：马尔克斯.txt"
CAP = 24  # max candidates kept per syllable

# Curated first-candidates (original hand table) -- kept as the prefix so the
# classic behaviour and golden tests are preserved.
PRIORITY = {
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

# Ultra-common characters boosted to the front of their syllable (only takes
# effect where they aren't already provided by PRIORITY).
COMMON = (
    "的一是不了人我在有他这中大来上国个到说们为子和你地出道也时年得就那要下以生会可"
    "自面方多后然者日都三小军二无同么经法当起与好看学进种将还分此心前又定见只主从"
    "里两向点手十民第公已工使情明性知全关正外间由问很最重并物应战头文体政美相被利"
    "等产或新己制身果加西月话合回特代内信表化老给世位次度门任常先海通教儿原东声提"
    "立及比员解水名真论处走义各入几口认条平系气题活尔更别打女变四神总何电数安少报"
    "才结反受目太量再感建务做接必场件计管期市直德资命山金指克许统区保至队形社便空"
    "决治展马科司五基眼书非则听白却界达光放强即像难且权思王象完设式色路记南品住告"
    "类求据程北边死张该交规万取拉格望觉术领共确传师观清今切院让识候带导争运笑飞风"
    "步改收根干造言联持组每济车亲极林服快办议往元英士证近失转夫令准布始怎呢存未远"
    "叫台单影具罗字爱击流备兵连调深商算质团集百需价花党华城石级整府离况亚请技际约"
    "示复病息究线似官火断精满支视消越器容照须九增研写称企八功吗包片史委乎查轻易早"
    "曾除农找装广显吧阿李标谈吃图念六引历首医局突专费号尽另周较注语仅考落青随选列"
    "武红响虽推势参希古众构房半节土投某案黑维革划敌致陈律足态护七兴派孩验责营星够"
    "章音跟志底站严巴例防族供效续施留讲型料终答紧黄绝奇察母京段依批群项故按河米围"
    "江织害斗双境客纪采举杀攻父苏密低朝友诉止细愿千值仍男钱破网热助倒育属坐帝限船"
    "脸职速刻乐否刚威毛状率甚独球般普怕弹校苦创假久错承印晚兰试股拿预谁益阳若哪微"
    "尼继送急血惊伤素药适波夜省初喜卫源食险待述陆习置居劳财环排福纳欢雷警获模充负"
    "云停木游龙树疑层冷洲冲射略范竟句室异激汉村哈策演简卡罪判担州静退既衣您宗积余"
    "痛检差富灵协角占配征修皮挥胜降阶审沉坚善妈刘读超免压银买皇养伊怀执副乱抗犯追"
    "帮宣佛岁航优怪香著田铁控税左右份穿艺背阵草脚概恶块顿敢守酒岛托央户烈洋哥索胡"
)


def gb_hanzi():
    """Yield (level, code, char) for every GB2312 hanzi."""
    out = []
    for hi in range(0xB0, 0xF8):
        for lo in range(0xA1, 0xFF):
            try:
                ch = bytes([hi, lo]).decode("gb2312")
            except UnicodeDecodeError:
                continue
            if len(ch) == 1:
                lvl = 1 if hi <= 0xD7 else 2
                out.append((lvl, (hi << 8) | lo, ch))
    return out


def read_corpus_freq():
    freq = Counter()
    if NOVEL.exists():
        raw = NOVEL.read_bytes()
        for enc in ("utf-8", "gb18030", "gbk"):
            try:
                text = raw.decode(enc)
                break
            except UnicodeDecodeError:
                text = ""
        for ch in text:
            if "\u4e00" <= ch <= "\u9fff":
                freq[ch] += 1
    return freq


def main():
    hanzi = gb_hanzi()
    print(f"GB2312 hanzi enumerated: {len(hanzi)}")
    freq = read_corpus_freq()
    print(f"corpus distinct chars counted: {len(freq)}")

    # built-in common boost: earlier index = higher priority
    boost = {}
    for i, ch in enumerate(COMMON):
        if ch not in boost:
            boost[ch] = i

    # readings per char
    syl2chars = defaultdict(list)   # syllable -> [(sort_key, char)]
    chars_with_any = 0
    for lvl, code, ch in hanzi:
        try:
            reads = pinyin(ch, style=Style.NORMAL, heteronym=True)
        except Exception:
            continue
        syls = set()
        for group in reads:
            for r in group:
                r = "".join(c for c in r.lower() if "a" <= c <= "z" or c == "v")
                if r:
                    syls.add(r)
        if syls:
            chars_with_any += 1
        for s in syls:
            key = (boost.get(ch, 10**9), -freq.get(ch, 0), lvl, code)
            syl2chars[s].append((key, ch))
    print(f"chars with readings: {chars_with_any}; syllables: {len(syl2chars)}")

    # assemble ordered TABLE with PRIORITY prefixes
    TABLE = {}
    for s in sorted(syl2chars):
        order = []
        seen = set()
        for ch in PRIORITY.get(s, ""):
            if ch not in seen:
                order.append(ch); seen.add(ch)
        for _, ch in sorted(syl2chars[s], key=lambda t: t[0]):
            if ch not in seen:
                order.append(ch); seen.add(ch)
        if len(order) > CAP:
            order = order[:CAP]
        TABLE[s] = "".join(order)

    # sanity: every candidate must be GB2312-encodable
    for s, chars in TABLE.items():
        for ch in chars:
            ch.encode("gb2312")

    total = sum(len(v) for v in TABLE.values())
    print(f"TABLE: {len(TABLE)} syllables, {total} candidate entries, "
          f"cap={CAP}")

    lines = ["# AUTO-GENERATED by software/script/build_pinyin_dict.py -- do not edit.",
             "# syllable -> candidate hanzi (ordered).",
             "TABLE = {"]
    for s in sorted(TABLE):
        lines.append(f"    {s!r}: {ascii(TABLE[s])},")
    lines.append("}")
    OUT.write_text("\n".join(lines) + "\n", encoding="ascii")
    print("wrote", OUT, OUT.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
