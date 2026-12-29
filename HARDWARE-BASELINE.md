# 8-bits 硬件统一基线 v1

Git 标签 `hardware-unified-v1` 是后续软件开发的起点。创建于 `feature/gpu-3d`。从标签建软件分支可用 `git switch -c software-v1 hardware-unified-v1`。已有开发分支可用 `git merge-base --is-ancestor hardware-unified-v1 HEAD` 检查是否包含基线，返回 0 表示包含。

## 新会话先读

主板、ROM、FPGA 位流、内核和驱动按本版固定。默认只开发应用、库和主机工具。若软件碰到限制，先检查接口、模拟器和实机的差异，再单独讨论硬件变更。无需为新应用重新烧录。应用由 Shell 单独启动，退出返回 Shell。文件管理器只浏览目录与属性，不嵌套启动程序。

| 部分 | 已验收的约定 |
| --- | --- |
| CPU 与启动 | Z80 7.3728 MHz，16 KiB Boot ROM V2，CF 根目录 OS.BIN 和 SHELL.BIN。系统时钟 100 Hz，IM2 中断 |
| I/O 端口，十六进制 | SIO 00–03，PIO 04–07，CTC 08–0B，CF 10–17 和 1E，GPU 40–4F |
| 存储 | CF 走 8 位 PIO 和内核 FAT16 接口。SD/TF 走 FPGA 的 FAT32 读取接口。两者路径和目录状态分开管理 |
| 图形 | Tang Nano 20K，统一位流 z8a。80×30 文本，640×480 RGB332 双缓冲，滚屏、裁剪、精灵、独立 32×32 光标。屏幕被拉宽时使用应用的宽屏补偿 |
| 3D | Voxel、实色和纹理三角形、索引网格、顶点变换和透视投影。2Bh 网格可选 8 位逆深度。每个场景先清深度，保留 SDRAM 700000h–74AFFFh，其他绘图命令不自动测深 |
| 声音 | PSG 共八路，七路音调和一路噪声。注意 48h/49h 的寄存器选择与光标端口复用，退出时关闭声音 |
| 版本索引 | 62dd2b6 飞机与太阳系，efdfbc2 深度与八路 PSG，d496750 鼠标应用，1786660 内核与鼠标驱动 |

[端口与命令表](Tang-nano-20k%28FPGA%20gpu%29/docs/port-map-v2.md) · [网格与声音](Tang-nano-20k%28FPGA%20gpu%29/docs/sky.md) · [深度与八路扩展](Tang-nano-20k%28FPGA%20gpu%29/docs/depth.md) · [FPGA 交接记录](Tang-nano-20k%28FPGA%20gpu%29/docs/gpu-v2-handoff.md)

## 写应用

- 以 [ABI.INC](software/src/common/ABI.INC) 为准。A 放十进制服务号，执行 RST 08h。旧 CF 诊断号 21 和 30 已退役，返回进位。不要直接接管 PIO 或更改中断配置。
- 保持中断可用。键盘中断使用备用 HL′，避免 EXX 和会破坏备用寄存器的算术库。C 程序沿用 [build_host.py](software/script/build_host.py) 的编译选项与 Z8AP 封装。将 ZE 放到 CF 的 /BIN，用 RUN /BIN/文件名.ZE 启动。
- 鼠标在应用内调用 47 打开，复位可能超过一秒。48 轮询间隔至少 5 ms，避开串口传输。进位置位表示失败，可重新打开或回退键盘。A 的低三位依次是左、右、中键，B 的位 6 和 7 分别表示 X、Y 溢出。HL 和 DE 是有符号增量，屏幕坐标用 x 加 HL、y 减 DE。点击用按下沿，拖动用持续按下状态。
- 退出前隐藏硬件光标、恢复文本模式并调用 49 释放鼠标。内核在应用退出时也会恢复键盘掩码。[驱动和诊断说明](software/doc/MOUSE.TXT) 包含接线、错误码和构建命令。

## 实机验收与复测

用户确认飞机、太阳系、深度缓冲和八路合成器通过。桌面能拖动窗口，文件管理器已验证 SD 目录。Voxel 能边走边转向或破坏方块。鼠标版继续用 z8a，无需更换 FPGA。

| Shell 命令 | 检查项目 |
| --- | --- |
| RUN /BIN/KMTEST.ZE | 同时移动鼠标、点击和按键，观察 KERR 与 MERR，Esc 返回 |
| RUN /BIN/PIXEL3.ZE | 拖标题栏、松开、切窗、浏览 CF 和 SD，Q 返回 |
| RUN /BIN/VOXEL.ZE | WASD 配合鼠标转向，右键建造、左键破坏，Q 返回后核对光标消失和键盘可用 |

[鼠标应用操作和重新编译](Tang-nano-20k%28FPGA%20gpu%29/docs/mouse-apps.md)。MSDIAG 是独立底层探针，普通应用使用内核服务。

## 主机模拟器边界

功能模型覆盖 RGB332、滚屏、硬件光标、Voxel、纹理和网格深度等路径。测试可挂模拟 SD 数据。普通窗口尚未将电脑鼠标接到 PS/2 设备，鼠标整机回归使用专用 PIO 模型和键盘中断注入。八路 PSG 的寄存器测试与离线导出不能代表模拟器实时播放。帧率、总线争用、音视频同步和真实外设时序仍以上板为准。

从仓库根目录执行，先准备 rom/bin/bootrom.bin 和 software/bin 下的 OS.BIN、SHELL.BIN、诊断及应用文件。Python 依赖见鼠标驱动说明，图形截图需要 Pillow。

```powershell
python -m unittest discover -s emulator/tests -q
python software/script/test_mouse.py
python software/script/test_mouse_apps.py
```

最后一项默认用 software/bin 的两份 ZE，经 ROM、内核、Shell 启动。加 --built 可改测 FPGA 工程 impl/mouse 的本地构建。该目录的 cf.img 和截图会重新生成。

## 冻结文件与恢复

[SHA-256 清单](hardware-unified-v1.sha256) 记录本次工作区的八个文件，未从实机回读。标签保存源码和清单。本机另存 `Tang-nano-20k(FPGA gpu)/impl/hardware-unified-v1.zip`，请随仓库另行备份，Git 不包含此压缩包。它只包含启动和鼠标复测所需文件，不含完整卡镜像或用户数据。

- FPGA/depth.fs 对应 impl/sky/depth.fs，与 impl/z8a/impl/pnr/z80_gpu_unified.fs 逐字节一致。布局布线 PLACE_OPT 和 ROUTE_OPT 均为 1。Logic 17431/20736，BSRAM 39/46，DSP 21.25/24。三个时钟域建立和保持 TNS 均为零，保留 PR1014 警告。
- ROM/bootrom.bin 对应 rom/bin/bootrom.bin。CF/ 下文件按卡上路径排列，主机测试时将 CF 根目录和 CF/BIN 内的程序文件放到 software/bin。恢复前先备份现有文件，在解压目录可用 `sha256sum -c hardware-unified-v1.sha256` 核验。
