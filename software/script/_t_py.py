import sys
sys.path.insert(0, r"D:\evand\Documents\someSourceCode\8-bits\tmp\pylibs")
from pypinyin import pinyin, Style
for ch in "女绿虐略行重长了的重乐":
    n = pinyin(ch, style=Style.NORMAL, heteronym=True)
    print(repr(ch), n)
