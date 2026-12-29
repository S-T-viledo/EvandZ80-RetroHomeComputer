import re
from pathlib import Path
c = (Path(r"D:\evand\Documents\someSourceCode\8-bits\software\src\app\editcjk\EDITCJK.C")).read_text()

def arr(name):
    m = re.search(name + r"\[[^\]]*\]\s*=\s*\{([^}]*)\}", c)
    if not m:
        m = re.search(name + r"\[[^\]]*\]\s*=\s*\{([^}]*)\};", c)
    body = m.group(1)
    return [int(x) for x in re.findall(r"-?\d+", body)]

syl = arr("ime_syl"); slen = arr("ime_syl_len"); soff = arr("ime_syl_off")
cboff = arr("ime_cboff"); ccnt = arr("ime_ccnt"); cgb = arr("ime_cgb")
NS = len(slen)
print("NS", NS, "len(syl)", len(syl), "cgb", len(cgb))
print("slen range", min(slen), max(slen))
print("soff max", max(soff), "cboff max", max(cboff), "ccnt max", max(ccnt))

def s_of(i):
    o = soff[i]; L = slen[i]
    return "".join(chr(b) for b in syl[o:o+L])
# find index for a syllable
def find(s):
    for i in range(NS):
        if s_of(i) == s:
            return i
    return -1
for s in ["ni","hao","ao","n","e","zhong","wen"]:
    i = find(s)
    print(f"syllable {s!r}: idx={i}", ("cands="+str(ccnt[i]) if i>=0 else ""))

def gb_cell(o): return (cgb[o]<<8)|cgb[o+1]
def commit_greedy(py):
    plen=len(py); pos=0; out=[]
    while pos<plen:
        progressed=0
        for L in range(min(6,plen-pos),0,-1):
            for i in range(NS):
                if slen[i]==L:
                    o=soff[i]; ok=1
                    for k in range(L):
                        if ord(py[pos+k])!=syl[o+k]: ok=0
                    if ok:
                        out.append(bytes([cgb[cboff[i]],cgb[cboff[i]+1]]).decode('gb2312'))
                        pos+=L; progressed=1; break
            if progressed: break
        if not progressed: break
    return out
for w in ["nihao","zhongwen"]:
    print(w,"->",ascii("".join(commit_greedy(w))))
# print ni cands
i=find("ni"); o=cboff[i]
print("ni cands:", ascii(bytes(cgb[o:o+2*min(ccnt[i],24)]).decode('gb2312')))
