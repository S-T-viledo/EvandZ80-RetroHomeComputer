import json, sys, zipfile, io, urllib.request, os
from pathlib import Path
ws = Path(r"D:\evand\Documents\someSourceCode\8-bits")
tmp = ws / "tmp"; tmp.mkdir(exist_ok=True)
dst = tmp / "pylibs"; dst.mkdir(exist_ok=True)

def get(url, timeout=60):
    req = urllib.request.Request(url, headers={"User-Agent": "python"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()

print("querying pypi json...")
meta = json.loads(get("https://pypi.org/pypi/pypinyin/json"))
url = None
for u in meta["urls"]:
    if u["packagetype"] == "bdist_wheel":
        url = u["url"]; break
print("wheel:", url)
data = get(url)
print("downloaded", len(data), "bytes")
zf = zipfile.ZipFile(io.BytesIO(data))
zf.extractall(dst)
print("extracted to", dst)
# verify
sys.path.insert(0, str(dst))
import pypinyin
print("pypinyin", pypinyin.__version__, "OK")
from pypinyin import pinyin, Style
for ch in "你好中国文字输入法电脑":
    print(ch, pinyin(ch, style=Style.TONE3, heteronym=False))
