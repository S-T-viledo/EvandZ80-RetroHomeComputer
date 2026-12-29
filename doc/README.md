# EvandZ80 技术介绍

EvandZ80 用一颗 7.3728 MHz 的 Z80 执行操作系统和应用程序。CPU 通过 I/O 端口把绘图命令交给 FPGA，显存、显示扫描和声音合成都由 FPGA 管理。这样，程序在 64 KiB 地址空间内就能控制一幅 640 × 480 的彩色画面。

## 从上电到命令行

复位时，16 KiB 启动 ROM 映射到低地址。主板上的两片 ATF22V10C 分别负责存储器选择和 I/O 译码。启动代码在 RAM 中准备好执行环境后，向 F0h 写入 D0=1，关闭 ROM 映射。CPU 随后可使用完整的 64 KiB RAM。

原生系统从 CF 卡根目录加载 OS.BIN 与 SHELL.BIN。内核使用 IM2 中断和 100 Hz 系统节拍，提供键盘、鼠标、文件和显示服务。Shell 从 FAT16 文件系统载入 ZE 程序。带独立资源的游戏需要把同名 DAT 放在程序所在目录。

CP/M 2.2 使用独立的启动镜像。加载器装入命令处理器 CCP、系统服务 BDOS 和适配本机的 BIOS。应用经 BDOS 访问控制台和逻辑磁盘。软件库将 A 到 L 盘分别组织成 8 MiB 卷，使用 USER 区分同一盘上的不同软件。

## 总线和外设

| I/O 端口 | 设备与用途 |
| --- | --- |
| 00h–03h | SIO 串行通信 |
| 04h–07h | PIO 并行输入输出 |
| 08h–0Bh | CTC 定时与计数 |
| 10h–17h、1Eh | CF 卡，8 位 PIO 传输 |
| 40h–4Fh | GPU、音频、TF 及命令响应 |

CF 卡承担系统启动和程序存储。TF 卡接在 FPGA 上，用于字库、图片和流媒体。两条存储通路独立，原生系统通过不同接口读取 FAT16 和 FAT32 卷。

## 图像和声音

文本显示为 80 列、30 行，每个字符占 8 × 16 像素。图形模式以 RGB332 编码颜色，单页占 307,200 字节。应用通过命令队列在后台页绘制，再切换到完成的页面。精灵、滚屏、裁剪和硬件光标减少了 CPU 搬运像素的开销。

三维应用可以上传顶点和索引，指定变换矩阵并执行透视投影。网格绘制支持逆深度测试，适合处理相互遮挡的三角形。音频由七个音调通道和一个噪声通道混合，经 I²S 送到功放。详细寄存器见 [FPGA 接口](../Tang-nano-20k%28FPGA%20gpu%29/README.md)。

## 电路图索引

- [6LAYER_SINGLE_BOARD](schematics/6LAYER_SINGLE_BOARD.pdf)
- [EXPANSION](schematics/EXPANSION.pdf)
- [gpu&sound](schematics/gpu%26sound.pdf)
- [IO](schematics/IO.pdf)
- [MAIN](schematics/MAIN.pdf)
- [Tang_GPU](schematics/Tang_GPU.pdf)
- [Tang_Nano_20K_3923](schematics/Tang_Nano_20K_3923.pdf)
- [WS5100S_NET_BOARD](schematics/WS5100S_NET_BOARD.pdf)
