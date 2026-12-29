# 桌面与 Voxel 鼠标版

使用当前带 47、48、49 号鼠标服务的 OS.BIN 和已验收的 depth.fs。无需重新烧录 FPGA。两个 ZE 独立复制到 CF 卡 /BIN，保留原内核和 TF 卡。从 Shell 启动。初始化时鼠标需要复位，可能等待一秒以上。

## RUN /BIN/PIXEL3.ZE

- 鼠标移动硬件箭头。左键点窗口置前，按住标题栏拖动，松开停止。右键切换窗口。
- 左键点 Main 下的 Files 或顶部 F Files。左侧可点 CF 或 SD。点目录进入，点文件查看属性。右键返回上级，在根目录右键回桌面。点标题栏左上角关闭。仍可使用原键盘操作。
- Q 退出。桌面按 M 重连鼠标。游戏、裁剪、测速子页面沿用原键盘操作。

## RUN /BIN/VOXEL.ZE

- 硬件准星固定在 (320,240)。每轴累计 6 个计数转动一格，每圈 128 格。向上移动抬头，向右移动右转。移动和点击同包时，先更新朝向再拾取。
- 左键破坏，右键建造，每次按下仅触发一次。出生点先右键放置，再左键拆掉，检查按住不会连续编辑。WASD 行走、空格跳跃、1–7 换材料、B 测速、Q 退出。
- M 重新打开鼠标。未检测到鼠标或协议失败时回退为方向键或 IJKL 转向、F 破坏、G 建造。

## 实现与验证

复用 4Fh / 4Eh 光标图像端口和 11h 定位命令。鼠标取样后至少跨过两个 100 Hz 时钟边界才再次轮询。按内核 B 寄存器的溢出标志分别忽略对应轴。鼠标和键盘共享 PIO，实机请特别检查边走边转、跳跃期间点击和退出后 Shell 的键盘响应。

在仓库根目录使用当前内核和 z88dk 构建。先建立 GPU 工程 impl/mouse 目录，再从 GPU 工程目录运行以下命令。

```powershell
python ../software/script/build_host.py tools/PIXEL.C impl/mouse/PIXEL3.ZE tools/FILES.C
python ../software/script/build_host.py ../software/src/app/voxel/VOXEL.C impl/mouse/VOXEL.ZE
python ../software/script/test_mouse_apps.py --built
```

仿真使用真实 ROM、OS.BIN、Shell 和两份 ZE。PIO 端口注入远程模式数据包，键盘通过 IM2 位中断测试。包含拖动、文件浏览与换盘、方块编辑、视角往返、溢出、行走和退出。实机验收通过。桌面可拖动窗口，Voxel 可在行走时转动视角或破坏方块。
