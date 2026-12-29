# EvandZ80 Retro Home Computer

一台以 Z80 为主处理器、以 Tang Nano 20K 驱动图形和声音的家用计算机。可运行原生 OS 和 CP/M 2.2。

## Windows 模拟器

安装带 Tk 的 Python 3.11 或更高版本，执行 `python -m pip install z80 Pillow sounddevice`。下载并解压整个仓库，双击以下入口。

| 入口 | 使用方法 |
| --- | --- |
| [Run-OS.cmd](Run-OS.cmd) | 原生系统。输入 `CD /BIN`、`DIR`，再用 `RUN WIZARD.ZE` 启动程序 |
| [Run-CPM.cmd](Run-CPM.cmd) | CP/M 软件库。输入 `TYPE START.TXT` 浏览盘符，或输入 `SX` |

点击 GPU 窗口捕获键盘，F12 释放。模拟器内的写入不会回写到软件源目录。

## 项目导航

- [技术介绍](doc/README.md) · [电路原理图](doc/schematics/) · [机箱与打印](3DcaseV4/)
- [GAL](hardware/ATF22V10C/) · [FPGA](Tang-nano-20k%28FPGA%20gpu%29/) · [位流](firmware/) · [启动 ROM](rom/)
- [原生系统](software/) · [CP/M](CPM/) · [模拟器](emulator/) · [模块测试](moduletest/)

主机交叉编译使用根目录下的 z88dk。媒体转换需另装 FFmpeg。第三方程序、字体及素材保留其原有授权条款。
