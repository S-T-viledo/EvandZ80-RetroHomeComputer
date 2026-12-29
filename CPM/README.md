# CP/M 2.2

双击根目录的 Run-CPM.cmd。脚本用 build 中的 loader、library、bdos、ccp 二进制和 software、samarux 目录生成临时 CF 镜像。点击 GPU 窗口输入，F12 释放键盘。重新启动会重建镜像。

在 A> 提示符输入 `TYPE START.TXT` 查看盘符，输入 `SX` 进入 SamaruX。B 盘是游戏，C 盘是文档，D、E 盘是语言工具，F 盘是实用程序，G 盘是文字处理与商业软件，H 到 K 盘存放系统软件，L 盘存放编辑器手册。各盘 USER 0 的 INDEX.TXT 列出目录。

## 从源码构建

在仓库根目录执行以下命令。首次构建需联网取得 Macro Assembler AS 和 CP/M 2.2 源码。

    powershell -ExecutionPolicy Bypass -File CPM/build.ps1 -Setup
    python CPM/tools/build_library.py
    python CPM/tools/test_library.py

仅使用随附固件时运行 `python CPM/tools/build_library.py --prebuilt`。盘内文件索引输出到 build/library.csv。实机镜像工具见 tools/make_cpm_cf.py。CP/M 软件和 SamaruX 保留各自的授权条款。
