import urllib.request
urls = [
 "https://raw.githubusercontent.com/pwxcoo/chinese-xinhua/master/data/word.json",
 "https://raw.githubusercontent.com/ruanyf/chinese-poetry/master/README.md",
 "https://raw.githubusercontent.com/mozillazg/pinyin-data/master/pinyin.txt",
]
for u in urls:
    try:
        req = urllib.request.Request(u, headers={"User-Agent":"python"})
        with urllib.request.urlopen(req, timeout=20) as r:
            data = r.read(2000)
        print("OK", u, "first2k bytes:", len(data), "| sample:", data[:80])
    except Exception as e:
        print("FAIL", u, "->", repr(e)[:120])
