# Tang Nano 20K 统一 GPU 交接

## 新会话从这里开始

用户已确认 62dd2b6 的 [JET 和 SOLAR](sky.md) 及 efdfbc2 的[深度缓冲与八路 PSG](depth.md) 上板正常。保留 z8a 位流。用户新增鼠标内核服务 47–49，[桌面与 Voxel 鼠标版](mouse-apps.md) 已通过实机验收。新软件开发以[硬件统一基线](../../HARDWARE-BASELINE.md) 为准。各应用从 Shell 独立运行。

仓库根目录为 `D:\evand\Documents\someSourceCode\8-bits`。以下路径相对 `Tang-nano-20k(FPGA gpu)`，以 PowerShell 从该目录执行。先看 `git status -sb`、`git log -3 --oneline --decorate` 和用户最新的上板反馈。

- 用户已确认 RGB565 竖纹修复版上板通过。此前 main 已快进至 `066475f`，仓库没有配置远端。保留 `gpu-unified-v1.1`（`d76cacb`）回退点。
- PIXEL3 上板验收已记录并合入本地 main（37c19d0）。保留仓库根目录的个人文件、tmp、3Dcase 和 MEDIA。
- feature/gpu-3d 的 f924e49 已通过[纹理足球](triangle.md)实机验收。用户确认纹理正常、明显更流畅，横向拉伸来自显示器，用 P 补偿即可。未实测帧率。后续见[通用引擎路线](engine-roadmap.md)。保留原有体素游戏，暂停城市游戏。

## PIXEL3 实机验收通过

首版 c3c5a0c 实机发现按 2 卡住，CF、游戏和裁剪进入后键盘失效。模拟器确认长整数运算改写了 PS/2 中断专用 HL'，串口送键未能发现。修复版用成对 16 位字处理 FAT32 和文件大小，精灵地址按 64 KiB 分段进位。已增加 test_pixel_keyboard.py，通过 IM2 逐位注入按下与释放，验证四个界面和退出。只换 CF 的 PIXEL3.ZE，沿用 pixel3-desk.fs，用户已确认键盘操作恢复正常，SD 实卡能正确显示目录内容。不要使用旧 pixel3-board.zip 中的程序。

PIXEL2 的 3ea5c53 已获用户实机确认，15 到 48 FPS，滚屏正常。PIXEL3 已通过上板验收，见 [上板说明](pixel3.md)。CF 用系统 FAT16 服务，SD 使用 [16h 只读接口](port-map-v2.md) 和 tools/FILES.C 中的 FAT32 遍历。保留 Shell 启动应用的工作流。下一阶段转向 3D，暂缓实体鼠标。

从 GPU 目录运行 ./scripts/test_pixel.ps1，产物在 impl/desk。独立构建 impl/desk02，布局布线 0/2。逻辑 14131/20736，CLS 8759/10368，BSRAM 36/46，DSP 14.5/24。g126、g63、pclk 为 128.012、65.207、82.086 MHz，建立保持 TNS 均为零，保留 PR1014 警告。仿真通过 tb_sector、tb_unified_top 和 tb_unified_media。模拟器检查 CF、FAT32 分区和跨簇目录、错误页、游戏 267 帧运动区域、复活、折返、通关与退出。PIXEL3 实卡目录已验收，未单独报告本版帧率。

## PIXEL2 历史记录

用户已确认首版 PIXEL 能运行，反馈游戏帧率低。后续 [PIXEL2 上板说明](pixel2.md) 对应 3ea5c53。

运行 `./scripts/test_pixel.ps1` 构建 Z80 程序、启动模拟器、检查滚屏并回放命令。输出在 `impl/pixel2`。位流独立构建目录为 `impl/scroll02`，PLACE_OPT=0、ROUTE_OPT=2。逻辑 14084/20736，CLS 8735/10368，BSRAM 35/46，DSP 14.5/24。g126、g63、pclk 分别为 139.243、67.439、78.430 MHz，建立与保持 TNS 都为零，仍有 PR1014 通用时钟警告。

主机端和硬件协议见 [端口表](port-map-v2.md)。模拟器用 display_frame() 叠加滚屏和光标，保留 pages 作为物理页。267 帧运动区域对照独立世界坐标重绘通过。tb_pixel 复用简化内存模型，桌面与裁剪帧各 307200 像素差异为零。tb_scroll 检查换页首行、跨行回绕、非法原点和退出复位。旧版 tb_host_v2、tb_unified_top、tb_gblit2、tb_gblit565 均通过。

tb_rgb565 使用高对比测试图完成 307200 像素比对，最慢行仍为 804/2000 周期。未重跑全部媒体和音频仿真。

## 首版 PIXEL 历史验收记录

首版源码位于 `676b7c5`，沿用 RGB565 修复位流，在 CF 的 BIN 目录添加 `impl/pixel/PIXEL.ZE`，Shell 执行 `RUN /BIN/PIXEL.ZE`。

1. Pixel Desk 有两个重叠窗口。Tab 或 T 切换前台，空格抓取，WASD 移动，再按空格放下。检查遮挡区域恢复、边界和文字。图标仅展示，暂未接鼠标。
2. G 进入原创横版游戏 Sky Relay。点按 D 持续向右跑，A 向左，S 停，空格或 W 跳。靠近平台末端起跳，跨过七个缺口到红旗，可收集八颗星。落坑或按 R 重来。Q 回到桌面，再按 Q 回 Shell。重点观察输入延迟、跳跃节奏、透明边缘和翻页撕裂。
3. 在 GPU 目录运行 `./scripts/test_pixel.ps1` 编译、从临时 CF 启动模拟器并进行 Icarus 回放。复用 Sunwell 的 ROM 和 OS 文件准备方式。若 zcc 报临时文件错误，先设置 `$env:TEMP=$env:TMP=$env:TMPDIR=(Resolve-Path ../tmp).Path`。截图、命令和参考帧在 impl/pixel。

主机库补齐 STREAM（每包最多 64 个四像素字），gpu_text 改用 0Ah 批量绘制。模拟器同步跳过两个填充字节，测试使用 RTL 普通字形。模拟器验证窗口置顶、移动、透明键、落坑、通关、重置和退出。首轮参考值如下。

| 场景 | FIFO 字节 | 模拟器约 T 状态 | RTL 忙周期 | 差异像素 |
|---|---:|---:|---:|---:|
| 桌面首次绘制含上传 | 2610 | 含启动，未单列 | 1703122 | 0 / 307200 |
| 窗口置顶 | 1140 | 860160 | 未测 | 未测 |
| 滚屏跳跃 | 570 | 491520 | 1168940 | 0 / 307200 |

模拟器按 4096 T 状态采样翻页。tb_pixel 复用 tb_gblit2 的六周期内存模型，连续投递命令，不含扫描争用、真实主机间隔和 HDMI。不能直接换算实机帧率。目前整页重绘，星星进入视口后完整显示，未实现通用精灵裁剪。后续先测实机节奏，再评估局部重绘和批量提交。

## 已验收的 RGB565 版本和历史复测步骤

本机产物见 `impl/gpu-v2-stripes/`，构建目录和媒体按仓库策略忽略。保留上一版 CF 的 UNIFIED.ZE、TF 的 PHOTO.565、PHOTO.RGB、HZK16.FNT、MOVIE.AV 和 MUSIC.PCM。优先临时加载 SRAM。若从 v1.1 升级，另按 [统一版指南](unified-gpu.md) 更新 CF 和 TF。

1. 启动 UNIFIED，按 5，至少等一秒。观察鼻梁、脸颊、手臂、灯罩和衣服边缘，按 s 记录 Frame check。按 1 对照，再切回 5。换图后重新检查，切换会清除上次结果。
2. 按 2 看长片、听伴音，按 3、4 检查音乐与合成器，按 q 返回。复测中文候选与输入、原 2D、Sunwell。
3. 若仍有竖纹，记录 s 的 OK / MISMATCH / no data、条纹位置是否固定、按 1 是否复现。MISMATCH 优先查 SDRAM 读写和采样。OK 只表示媒体写入与行缓冲输入的 32 位滚动签名一致，不能验证行 RAM 读口、HDMI 或显示器。可在行 RAM 后注入固定列号和高对比竖线对照，再检查像素对选择和 HDMI 采样。no data 时等完整帧后再按 s。

### 竖纹排查依据

原始文件 `MEDIA/z-image-turbo_00023_.png`。PHOTO.565 长 614400 字节，SHA-256 为 `b292032ac455c0b5d400658140eac9e085af09b30d91c662b11ebe76c26eceb6`。解码后未见同样拖影，按高位还原为 RGB332 与旧图逐像素一致。照片有接近 16 像素一组的变化，和一次读取 8 个双像素字的边界吻合。这是排查线索，照片无法证明电气根因。

只改动 rtl/sdram_ctrl.v 的 LINE8。保留 BL1，同行读 8 次，列读间各留一个 NOP，最后一次自动预充电。独立 5 位计数器产生列读与延迟 CAS 的 data_ready 脉冲，避免连续字切换正好落在延后采样边沿。不要把单次读写计数器改为共用。RGB332 单读、视频、字库、旧引擎读写和 HDMI 不变。旧版每行最多 524 周期，修改后有意用更多周期换采样余量。仿真只验证逻辑与理想模型，不模拟所有板级延迟。

## 架构与兼容要求

- 统一入口在 rtl/z80_gpu_unified_top.v。126 MHz 主机与像素准备、63 MHz 引擎与 SDRAM、25.2 MHz 像素。维持现有时钟约束，注意跨时钟域的同步。rtl/unified_hdmi.v 有八槽缓冲、控制与颜色同步锁存和 TMDS 寄存。旧版本曾有彩点，避免改回组合输出。
- [端口表](port-map-v2.md) 定义 40h–4Fh。44h 模式、45h 翻页、46h 按字节送绘图命令、47h 状态。主机总线 rtl/host_bus_interface.v 对光标命令有本地拦截。包头和数据字都是 5 字节。扩展指令先核对 rtl/gfx_command_fifo.v 的长度分派和 rtl/blit_engine.v 的参数解码，再同步主机、模拟器和测试。不要占用已有的 11h 光标命令。
- 4Ah 的 13h 是直接显示 16 位图；14h、15h 分别选择 16/8 位绘图页。先停媒体、排空引擎，再等 4Ah bit7 在帧边界更新。旧绘图颜色仍是 RGB332，fb565_bridge 把一字拆成两次物理操作，按掩码扩展写入，读回截取高位。COPYFB 和 AFILL 仍按旧精度工作。AFILL 目前按整字节插值，不能当作原生 RGB565 分通道混色。
- SDRAM 字节地址为 000000h / 080000h 两页 RGB332，100000h 素材，200000h 中文字库，300000h 起图片与视频页，400000h / 500000h 两页 RGB565，600000h–695FFFh 独立 RGB565 照片。不要把 600000h 直接拿来存纹理。中文从 TF 上 HZK16.FNT 冷启加载，4Ah bit6 表示自动写完。
- rtl/sdram_framebuffer_scanout.v 优先刷新和行填充，再服务引擎。640×480@60 每行预算 2000 个 63 MHz 周期。16 位扫描每行 40 组，320 个 32 位字。T_RCD=1，地址保持到列命令，写掩码在顶层提前寄存。更改控制器延迟要同步检查这两处。
- 2D 现有 CLEAR、FILL、LINE、BLIT、BLIT_T、STREAM、字符、COPYFB、AFILL、RECT。3D 的 20h–26h 包括射线、深度列和体素命令，见 rtl/raycast_col.v、rtl/voxel_frame4.v 与 [Sunwell](sunwell.md)。整张地图在主机，GPU 维护局部窗口。

## 下一阶段建议和验收

1. **2D 先做一个最小场景**。用已有 STREAM 和 BLIT_T 跑透明角色、滚动背景、可拖动遮挡窗口，同时记录每帧命令字节、引擎忙周期、翻页间隔和画面差异。先测旧路径，再选加速点。
2. **裁剪与窗口**。先定义有符号坐标和裁剪矩形，覆盖四边越界、全裁掉、未对齐和透明键。检查 COPYFB 同页重叠的四个方向，避免复制时覆盖尚未读到的源。再评估脏矩形、滚屏起点寄存器、精灵批量列表、翻转与 Tilemap。原生 RGB565 需单独定义颜色、步长、透明键和混色语义，不能擅改旧 opcode。
3. **3D 以小型可驾驶街区为原型**。先用 320×240、现有体素道路和建筑、车辆精灵、追尾相机、遮挡与碰撞验证每帧开销。对比两种色深。仅在时序、BSRAM、CLS 和带宽允许时加纹理、雾或三角形深度测试。没有实测之前不承诺完整开放世界。
4. 每个阶段对照旧模式和参考帧，做独立布局布线，记录建立与保持时序、CLS、BSRAM、DSP 和行超时。不要只按 Logic 剩余比例估算。若时序回退，先看 .timing_paths。V2 曾通过拆开 AFILL 与射线颜色寄存器、提前寄存 DQM、分级 HDMI 输入和独立媒体校验数据线收敛时序。

## 构建与回归

最新上板文件为 `impl/gpu-v2-stripes/unified-rgb565-gap.fs`，SHA-256 为 `c975f8d9b1cf08ce540e90bf1557034b1c21ea0b0428f2e02cc270b32a7c1899`。不要误用旧包 gpu-v2-rgb565.zip 里的位流。测试用 CF 和 TF 文件仍可从旧包获取。

本机使用 Gowin Education 1.9.11.03，目标 GW2AR-LV18QN88C8/I7。0/2、1/1、2/2 三组 place/route 都通过，交付选择 0/2，默认脚本未设环境变量时为 2/2。报告在 `impl/v2gap02/impl/pnr/`。逻辑 14012/20736，CLS 8690/10368，BSRAM 35/46，DSP 14.5/24。g126、g63、pclk 的最高频率为 136.360、65.489、86.825 MHz，建立和保持 TNS 均为零，保留 PR1014 通用时钟布线警告。下一阶段优先关注 CLS 和 63 MHz 路径。

在新 PowerShell 中从 GPU 目录执行以下命令。构建会写入 impl/pnr，文件头含时间，重建文件哈希可以不同。

~~~powershell
$env:PLACE_OPT = '0'
$env:ROUTE_OPT = '2'
"source scripts/build.tcl","exit" | & C:/Gowin/Gowin_V1.9.11.03_Education_x64/IDE/bin/gw_sh.exe
New-Item -ItemType Directory -Force tmp/unified | Out-Null
python tools/pack_unified.py picture565 MEDIA/z-image-turbo_00023_.png tmp/unified/PHOTO.565
./scripts/test_unified.ps1 -Photo tmp/unified/PHOTO.565 -Commands ../tmp/voxel/edges/spawncmd.bin -Frame ../tmp/voxel/edges/spawn-after.bin
~~~

- 本机 Icarus 在 D:\evand\tools\iverilog\iverilog-v14\bin，可用 -Bin 覆盖。没有原图时省略 -Photo，tb_rgb565 使用相邻字互补的高对比图。没有体素回放文件时先按 [Sunwell](sunwell.md) 生成配套的 cmds.bin 和 frame.bin 并替换路径。z88dk 若报临时文件错误，可以将 TMP、TEMP、TMPDIR 指向仓库根目录中不含空格的 tmp 子目录。
- 本轮聚焦回归日志在 `impl/v2-stripes/`。tb_rgb565 检查列号、列读间隔、第八次自动预充电、完整帧、下一帧首行预取、读回签名和行期限。实际照片和高对比图都通过 307200 个像素比对，最慢行均为 804/2000 周期。tb_unified_top、tb_sdram_read、tb_unified_photo 也已通过。前序版本包含体素 76800 次写回、音视频速率、双格式 HDMI、透明贴图和中文字库测试；不要把前序结果当成本版全套回归。
