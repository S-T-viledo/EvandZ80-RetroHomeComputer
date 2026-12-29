import urllib.request
cands = [
 "https://raw.githubusercontent.com/ruddfawcett/hanziDB.csv/main/hanziDB.csv",
 "https://raw.githubusercontent.com/ruddfawcett/hanziDB.csv/master/hanziDB.csv",
 "https://raw.githubusercontent.com/tsroten/zhon/develop/README.rst",
 "https://raw.githubusercontent.com/skishore/makemeahanzi/master/dictionary.txt",
]
for u in cands:
    try:
        req = urllib.request.Request(u, headers={"User-Agent":"python"})
        with urllib.request.urlopen(req, timeout=25) as r:
            data = r.read()
        print("OK", u, "bytes:", len(data), "head:", data[:100])
    except Exception as e:
        print("FAIL", u, "->", repr(e)[:90])
