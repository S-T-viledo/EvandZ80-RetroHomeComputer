import urllib.request
cands = [
 "https://raw.githubusercontent.com/ruddfawcett/hanziDB.csv/master/hanziDB.csv",
 "https://raw.githubusercontent.com/tdamdouni/PythonDataScience/master/.../no",
]
for u in cands:
    try:
        req = urllib.request.Request(u, headers={"User-Agent":"python"})
        with urllib.request.urlopen(req, timeout=25) as r:
            data = r.read()
        print("OK", u, "bytes:", len(data))
        print("head:", data[:200])
        open(r"D:\evand\Documents\someSourceCode\8-bits\software\script\_data\hanziDB.csv","wb").write(data)
        print("saved")
        break
    except Exception as e:
        print("FAIL", u, "->", repr(e)[:140])
