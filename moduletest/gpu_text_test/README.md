# Z80 → Tang Nano 20K 80×30 文本显卡测试

这是由现有启动 ROM 从 CF 根目录加载的独立 RAM 测试程序。只需替换卡上的
`OS.BIN`，上电即可测试 GPU；程序入口为 `D000h`，串口为 **115200 8N1、无流控**。

采用当前已实现的 Stage 3B 协议：640×480 VGA、80×30 文本、Terminus 8×16、
RGB332 前景/背景色和 Normal/Bold。显卡位于第一物理扩展槽，端口为 `40h–43h`。

## 文件与构建

结构沿用 `code` 中其他硬件测试项目：

| 文件 | 用途 |
|---|---|
| `gpu_text_test.asm` | 独立测试入口、自动检查、VGA 测试画面、串口诊断 |
| `hardware.inc` | GPU 端口、命令、错误码；引用 OS 公共主板常量和内存约定 |
| `gpu.inc` | 可复用的轮询文本驱动 |
| `serial.inc` | 引用现有 SIO 初始化、输出与十六进制格式化程序 |
| `build.bat` | 调用仓库内 z80asm，打包启动文件 |
| `gpu_text_test.bin` | 在 D000h 执行的裸载荷，供构建和验证使用 |
| **`OS.BIN`** | **应复制到 CF 根目录的文件，含 16 字节 Z8OS 文件头** |
| `verify.py` | 文件头/CRC 校验，以及可选的 Z80 机器码模拟验证 |

当前修正版 `OS.BIN` 的载荷为 2965 字节，完整文件为 2981 字节，CRC16 为
`018B`。重新构建后以脚本输出为准。该版本也修正了第 02 阶段的测试自身：
发送 `02h` 后会先等待 Pending 确认，再检查 `85h`，不再依赖随机的总线同步相位。

运行本目录的 `build.bat`。脚本使用 `../../z88dk/bin/z80asm.exe`，并复用
`../../z80-os/kernel/pack_os.ps1` 生成 ROM 已支持的 Z8OS 文件头和
CRC-16/CCITT-FALSE。成功后必须看到 `Build successful`。

载荷采用与现有 RAM 内核一致的 `org 0 / phase D000h`，不包含从 0000h 到
CFFFh 的填充；入口偏移和 BSS 大小都为 0。栈从 D000h 向低地址增长。

## CF 部署与运行

1. 在电脑上备份 CF 根目录原来的 **`OS.BIN`**，以便恢复正常系统。
2. 将**本目录生成的 `OS.BIN`** 复制到 CF 根目录，替换同名文件。
3. 保留卡上的 `SHELL.BIN` 即可，本测试直接运行，不加载 Shell。
4. 安全弹出 CF，在 Z80 断电时插卡。连接串口终端，设置 115200 8N1。
5. 确认显卡运行支持主机接口的 **Stage 3B `z80_gpu_top` 位流**，接好扩展槽和 VGA，
   然后上电。接入带 WAIT/INT MOSFET 的扩展板时，使用已明确释放这两根线的修正版
   位流，见 `../../Tang-nano-20k(FPGA gpu)/docs/z80-wait-release-fix.md`。
   早期 STM32 验证位流将 pin54/75 留作内部上拉输入，可能拉低 /WAIT，导致连 ROM
   串口输出都没有；这种情况需要更新一次 FPGA 位流，CF 测试程序仍可沿用。
6. 等待串口输出 `GPU BUS TEST PASS`，检查 VGA 画面。测试结束后画面保持，按系统
   Reset 可重跑。
7. 恢复正常 OS 时，将备份的原 `OS.BIN` 放回 CF 根目录即可。

**无需烧录或重建 Z80 ROM，也无需替换正常系统的 SHELL.BIN。不要把
`gpu_text_test.bin` 重命名成 OS.BIN：它缺少启动文件头。**

## 自动检查与预期画面

串口依次报告 8 个阶段，诊断数字采用十六进制：

| 阶段 | 检查 |
|---|---|
| 01 | 等待 FPGA 初始化，取消遗留命令/错误，验证 Ready 和空闲命令寄存器 |
| 02 | 发出定位命令但暂不发送参数，检查 Status=85h、Pending=02h，再用 CANCEL 恢复 81h |
| 03 | 设置白色前景、黑色背景、Normal，清屏并确认光标为 (0,0) |
| 04 | 请求 (255,255)，确认 FPGA 钳位到 (79,29) |
| 05 | 直接字符端口写入右下角后回绕到 (0,0)，再通过 06h 命令写一个字符 |
| 06 | 07h 字符串命令：长度 0、3、255；检查光标和命令完成状态 |
| 07 | 直接字符流：长度 0、256；检查零长度与 16 位长度循环 |
| 08 | 连续写入 2400 个单元，逐行检查光标，绘制测试画面并检查最终状态 |

成功时的末尾输出为：

```text
08 PASS: 2400-cell stream, demo, final cursor 00,00
GPU BUS TEST PASS - STATUS=81 CMD=00 CURSOR=00,00
Check VGA colors, normal/bold, blue background and borders.
Reset to repeat. Restore the original CF OS.BIN to boot the OS.
```

VGA 上应看到：

- 青色粗体标题 `Z80 -> FPGA TEXT VRAM OK`。
- 80×30、8×16 和端口说明。
- 白、红、绿、黄、蓝、品红、青、灰八种颜色，交替使用 Normal/Bold。
- 同样的字母、数字和 `#@MWil` 分别用 Normal、Bold 显示。
- 一条蓝底白字粗体文本。
- 左右两侧各一列 `|`，其余未被文字覆盖的位置是点阵背景。
- 最底行左端 `(0,29)` 是 `@`，右端 `(79,29)` 是 `#`。

串口 PASS 表示命令状态和光标检查通过；颜色、字形、背景和显示稳定性由 VGA
实测验收。协议目前不提供显存内容读回，所以串口结果不能独立证明像素显示正确。

## 接口约定

| 端口 | 写 | 读 |
|---|---|---|
| 40h | 命令 | 状态 |
| 41h | 参数/数据 | 当前待完成命令 |
| 42h | 字符流 | 光标列 |
| 43h | 保留 | 光标行 |

状态 bit7=签名，bit6=错误，bit2=待参数，bit1=Busy，bit0=Ready。
80×30 单元格式为字符、前景色、背景色、属性各一字节，属性 bit0 选择 Bold。
颜色为直接 `RRRGGGBB`；光标指字符写入位置。

本测试只使用轮询。FPGA 当前没有命令 FIFO，也没有实现 `/WAIT`、`/INT` 功能。
写命令前、复位初始化后、清屏后都等待就绪；就绪和命令参数已完成分别判断。
发送 `02h/03h/04h/05h/06h/07h` 后，驱动还会读取 `41h`，确认 FPGA 已经把该
opcode 放入 Pending，再发送参数；这一步用于隔离异步 FPGA 总线同步延迟。
测试期间关闭 Z80 可屏蔽中断，GPU 调用不与 ISR 交错。超时使用有限次数循环，
不依赖内核 tick 或中断。

Z80 主频按公共约定为 3.6864 MHz，使用普通 `IN/OUT`。当前 FPGA 写入同步延迟
远小于相邻测试指令之间的间隔；实际电平转换和板级时序仍以硬件验收为准。
原 STM32 的 GPIO 模拟时序无需移植到 Z80。Z80 无法像 STM32 那样用 GPIO 单独
切换 GPU RESET，所以驱动启动时等待 FPGA 自身初始化，再发送 00h 恢复协议状态。

第一物理槽在硬件网络中称 `/SLOT0_CS`，GPU 规划中也称 SLOT1，地址均按
40h–4Fh 窗口。A2/A3 当前不译码，软件只访问上述四个端口。电平转换沿用
SN74LVC4245A 转接板方案。

## 驱动调用约定

`gpu.inc` 依赖 `hardware.inc`，不调用 OS 服务。下列接口保持 BC、DE、HL、IX、IY；
AF 可改变。成功返回 Carry=0；失败返回 Carry=1、A=错误码，并记录
`gpu_last_error`；`gpu_last_status` 保存最近一次状态采样。

| 接口 | 输入/作用 |
|---|---|
| `gpu_init` / `gpu_cancel` | 等待可写，取消待完成命令并清错 |
| `gpu_wait_idle` | 有界等待就绪，检查错误和待参数状态 |
| `gpu_clear` | 清屏并等待完成 |
| `gpu_set_cursor` | D=列，E=行 |
| `gpu_set_foreground` / `gpu_set_background` | A=RGB332 |
| `gpu_set_attributes` | A=属性，0=Normal，1=Bold |
| `gpu_putc` | A=字符，写 42h |
| `gpu_command_char` | A=字符，使用 06h 命令 |
| `gpu_puts` | HL=零结尾字符串，走 42h，无 255 字节限制 |
| `gpu_write` | HL=数据地址，BC=16 位字节数；0 表示不输出 |
| `gpu_write_string` | HL=数据地址，B=0–255 字节数，使用 07h 命令 |

所有字符都是原始字形码，不解析 CR/LF、退格和 ANSI 序列；写满屏幕后回绕，
没有滚屏。以后接入 OS 控制台时，应由控制台层提供这些语义。

## 失败诊断

失败示例：

```text
GPU FAIL stage=01 error=E1 status=FF pending=FF cursor=FF,FF last_expected=00,00
```

| 错误码 | 含义与检查方向 |
|---|---|
| E1 | 超时前未得到有效接口状态；检查供电、Stage 3B 位流、40h 基址、槽片选、数据方向和读通路 |
| E2 | 有效接口持续忙/未就绪；检查 GPU RESET、初始化是否能结束 |
| E3 | FPGA 粘滞错误标志置位；结合阶段检查数据、命令和总线时序 |
| E4 | 本应空闲时仍等待参数；检查参数写入是否丢失 |
| E5 | 状态/命令/坐标读回与测试预期不符；检查读写通路、地址线和重复/丢失的写入 |

`status` 是驱动最近采样值；`pending`、`cursor` 在报告失败时重新读取；
`last_expected` 是最近一次光标检查的期望值，只在光标检查失败时用于直接比较。
如果没有出现 `[Z80 GPU TEXT TEST @ D000]`，先检查 ROM 加载输出、CF 文件名和
串口设置。如果串口已 PASS 而 VGA 不正确，再检查显示链路和实际画面。

## 软件验证

文件校验只需要 Python 标准库：

```text
python verify.py
```

可选的机器码模拟验证依赖 `z80==1.2.0`，建议安装到 Python 虚拟环境：

```text
python -m pip install z80==1.2.0
python verify.py --emulate
```

模拟器直接执行构建的 Z80 载荷，连接一个 Stage 3B 寄存器行为模型；检查文件头、
CRC、内存界限、全部 8 个阶段、最终字符/属性/边界、Busy 等待及遗留命令恢复。
另外注入 FFh/00h 无响应、持续 Busy、粘滞错误和首字符丢写，检查错误路径有界退出。
模型还检查程序没有访问 CF 写端口或 ROM 禁用端口。

本版本上述软件验证已通过。模拟不包含真实 FPGA CDC、电平转换延迟和 VGA 扫描，
最终以 Z80 + 显卡上板结果验收。

## 实机通过与 OS 集成

修正 FPGA 写入采样后，独立测试的 8 个阶段及 VGA 新画面已经在 Z80 实机全部
通过。修正版位流及证据见 GPU 工程的 `docs/z80-write-capture-fix.md`。

随后驱动已加入 `z80-os/kernel/gpu.asm`，硬件端口放在 `z80-os/common/hw.inc`，
公开服务以追加方式加入 `z80-os/common/abi.inc`。冻结 ROM 不变，串口控制台不变；
Shell 使用 `GPU` 命令显式测试 OS 驱动。正常部署应改用 `z80-os/kernel/OS.BIN`
和匹配的 `SHELL.BIN`，不再把本目录的独立诊断 OS.BIN 当作日常系统文件。
