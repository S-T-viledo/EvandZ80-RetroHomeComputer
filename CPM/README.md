# CPM —— CP/M 2.2 移植到 8-bits Z80 主机

把 Digital Research CP/M 2.2 移植到本仓库的 Z80 单板机（Tang Nano 20K + CF）。
完整分析见 **[PORTING-ANALYSIS.md](PORTING-ANALYSIS.md)**（架构、硬件映射、设计决策、
工作分解、风险）。本文件只记录目录现状与构建方法。

## 目录

```
CPM/
  PORTING-ANALYSIS.md   移植分析（先读这个）
  DESIGN.md             P1 设计定稿：布局 / 磁盘几何 / 引导流程
  build.ps1             构建脚本：汇编 CCP/BDOS/CBIOS/控制台测试并转二进制
  bios/
    CPMCONF.INC         布局/几何/卷常量（单一事实源）
    cbios.asm           CBIOS 主文件（跳转表 + BOOT/WBOOT）
    console.inc         控制台例程 + SIO 驱动（cbios 与测试共用）
    cfdrv.inc           CF 8 位 PIO 驱动（适配自内核已验证驱动）
    disk.inc            磁盘 BIOS：SELDSK/SETTRK/.../READ/WRITE + DPB + disk header + 扇区转换
    console_test.asm    控制台冒烟测试 ROM
  tools/
    cpm_conf.py         解析 CPMCONF.INC（主机侧配置 + 扇区换算）
    inspect_cpm_disk.py 8 吋 CP/M 盘镜像（77×26×128）检查工具
    test_console.py     在模拟器里跑控制台冒烟测试
  cpm22-asm/            [gitignored] brouhaha/cpm22 克隆：原版 BDOS/CCP 汇编源码
  cpm-archive/          [gitignored] cpm.z80.de 存档：手册 + 原始源码 + 盘镜像
  build/                [gitignored] 工具链(asw/)、参考盘(ref/)、汇编产物(*.p/*.bin/*.lst)
```

`cpm22-asm/`、`cpm-archive/`、`build/` 都不入库（见 `.gitignore`），可由脚本重新获取。

## CP/M 软件库（`software/`）

可在 CP/M-80/86 上运行的软件参考库，按功能分类（类目参照 retroarchive.org/cpm 体系）。
两个来源：**cpm.z80.de** 官方存档 + **retroarchive.org** 商业软件存档。原始压缩包统一
存放在 `software/_originals/`（gitignored，`*.zip` 全局忽略）。解压/整理脚本见
`tmp/download_cpm_software.ps1`、`tmp/organize_cpm_software.ps1`、`tmp/extract_arc.py`。

```
software/
  systems/      操作系统与主板支持
  languages/    编程语言与开发工具（编译器/汇编器/解释器）
  wordproc/     字处理与文本编辑
  games/        游戏与娱乐
  business/     商业软件（表格等）
  utilities/    实用工具（调试器/反汇编/磁盘工具等）
  docs/         手册与文档（PDF/指南）
  _originals/   原始 zip/ARK 压缩包
```

### 重点条目

| 分类 | 目录 | 说明 |
|------|------|------|
| systems | `cpm22/` | ⭐ DRI 官方编译 CP/M 2.2 系统盘：CPM.SYS + DDT/PIP/ED/ASM/STAT/SUBMIT/XSUB |
| systems | `zsdos/` | ZSDOS（Z80 DOS，4 盘：源码+工具+手册） |
| systems | `mpm20/` | MP/M 2.0 多用户操作系统 |
| systems | `compupro/` | Compupro 主板支持大全（1300+ 文件：CPM86/CPM68K/MPM-816/BIOS 等） |
| languages | `c80/` | C/80 v3.1 编译器（Whitesmiths 系） |
| languages | `bascom/` `bascom53/` | BASCOM-80 编译器（两版本，含 MBASIC） |
| languages | `masm80/` `z80asm/` | MASM-80 / Z80ASM 汇编器 |
| languages | `modula2/` `mixc/` `aplz/` | Modula-2 / MIX-C / APL 语言系统 |
| languages | `f80/` `forth80/` `dxforth/` `z80forth/` | 各代 FORTH |
| wordproc | `wordstar33/` `wordstarpro33/` `wordstar40/` | WordStar 3.3 / Professional 3.3 / 4.0 |
| wordproc | `nvedit/` `tmaker/` | NVEdit 2.2 / T/Maker 字处理（双盘） |
| games | `zork/` | Zork I/II/III（CP/M-80） |
| games | `manygame/` `ccgames/` | 游戏合集（Adventure/Chess/Zork；CBASIC 游戏 106 个） |
| games | `nemesis/` | Nemesis 地牢冒险（含 PDF 手册） |
| business | `suprcalc/` | SuperCalc 电子表格 |
| utilities | `zsid/` `disasm/` `slrdis/` | ZSID 调试器 / 反汇编器 |
| utilities | `moveit/` `flashprint/` `z80tools/` `tools86/` | MOVE-IT! 磁盘工具 / FlashPrint 打印 / Z80+CPM-86 工具集 |
| docs | `LIB-80/LINK-80/MACRO-80.pdf` | DRI 工具手册 |

### 提取说明

- **WS4.ARK（WordStar 4.0）**：SEA ARC 格式，标准工具（7-Zip/WinRAR/bsdtar）均不支持，
  用 `tmp/extract_arc.py`（按 SEA ARC arclzw.c 权威算法移植：29 字节头 + LZW + RLE + 16 位 CRC）
  提取。12 个条目中 11 个 CRC 校验通过；**WSPRINT.OVR 源数据损坏**（LZW 流在 ~17KB/150KB 处
  失步），已剔除并在 `wordproc/wordstar40/EXTRACTION-NOTE.txt` 说明。该包为部分发行版（无 WS.COM 主程序）。
- **wgrep/wgrep.arc**：同为 ARC 格式，`extract_arc.py` 可完整提取（5 文件 CRC 全过）。
- **Z80ASM / zork123_80 / ccgames**：含 .NET 不支持的压缩方法（implode 等），改用 7-Zip 提取。
- **Z80TOOLS / TOOLS86**：内嵌子 zip，已二次解压到 `disk1..3/`、`cpm86pr2/`、`dos86pr2/`。

## P0 状态：✅ 完成（工具链 + 汇编验证）

- **汇编器**：Macro Assembler AS（`asl.exe` + `p2bin.exe`，Alfred Arnold，GPL），
  官方 win32 预编译包，下载到 `build/asw/`。
- **汇编结果**：`bdos.asm`、`ccp.asm` 均 **0 错误 0 警告**。
  - BDOS 代码 3453 字节 → `bdos-44k.bin` 3584 字节（44k 布局，origin=9C00h）
  - CCP  代码 1887 字节 → `ccp-44k.bin`  2048 字节（origin=9400h）
- **结构验证**（查 `build/bdos-44k.lst`）：`bios` 基址解析为 `0AA00H`，17 个 BIOS
  跳转表入口（`bootf`…`sectran` = `bios+3n`）全部正确，BDOS 对它们的 `call/jmp`
  已汇编成正确机器码（如 `call conoutf` = `CD 0C AA`）。
- **未做**：与真实 CP/M 2.2 盘逐字节比对——`22srcimg` 两张盘是**源码盘**（PL/M+ASM），
  不含已编译系统模块，故无可比对二进制。源码作者已验证过其正确性；如需逐字节复核，
  需另找一张使用相同 origin 的真实系统盘。
  - **更新**：已从 cpm.z80.de 下载 `cpm22-b.zip`（DRI 官方编译的 CP/M 2.2 BINARY，
    含 CPM.SYS + DDT/PIP/ED/ASM/STAT/SUBMIT/XSUB 等），解压在 `software/cpm22/`，
    可用于逐字节比对。

## P1 / P2 / P3 状态：✅ 完成

- **P1 布局设计**（见 [DESIGN.md](DESIGN.md)）：核实关 ROM 后整 64 KiB 皆 RAM；
  布局 TPA `0100h-D7FFh` / CCP `D800h` / BDOS `E000h` / BIOS `EE00h`（试汇编验证
  `bdosl=E000h`、`bios=EE00h`）；磁盘几何 SPT=32（1 磁道 = 8 个 CF 扇区）、2 MiB 卷、
  CF 卷起 LBA 16384。常量集中在 [bios/CPMCONF.INC](bios/CPMCONF.INC)。
- **P2 CBIOS 控制台**（见 [bios/cbios.asm](bios/cbios.asm)）：17 项跳转表 + SIO 控制台
  （CONST/CONIN/CONOUT）+ BOOT/WBOOT + 磁盘占位。控制台例程与 SIO 驱动在
  [bios/console.inc](bios/console.inc)，与冒烟测试共用同一份代码。
- **冒烟测试通过**：[bios/console_test.asm](bios/console_test.asm) include 同一 console.inc，
  作为 ROM 在模拟器里运行，打印横幅并回显输入。`python CPM/tools/test_console.py`
  → 输出 `'CPM CBIOS CONSOLE TEST\r\nHELLO\r\n'` → PASS。验证了 SIO 初始化 + CONOUT +
  CONIN（含新写的 `sio_getc`）。
- **asl 三个坑**（已踩平）：以字母开头的十六进制字面量必须带前导 0（`e000h` 报错，
  `0e000h` 才对）；Z80 模式用 `jp`（`jmp` 只在 `.cpu 8080` 模式有效）；源码不接受 `0x`
  前缀十六进制（用 `0Fh`，适配内核代码时要把 `0x0F` 改掉）。
- **P3 CBIOS 磁盘**（见 [bios/disk.inc](bios/disk.inc)、[bios/cfdrv.inc](bios/cfdrv.inc)）：
  完全解码 BDOS 磁盘参数契约——SELDSK 返回 16 字节 disk header（HL），其 +10 指向 15 字节
  DPB（SPT/BSH/BLM/EXM/DSM/DRM/AL0/AL1/CKS/OFF），BDOS 靠相邻 move 把 dpblk 装进 dpbaddr；
  SETTRK 磁道号在 BC（16 位，故 512 磁道合法）；SECTRAN 用转换向量（0 基逻辑→1 基物理）。
  CF 驱动适配自内核已验证的 CFPIO/CFWRITE（保留缓冲数据总线回读校验、OTIR 块写、写完成等待）。
  128↔512 转换：linear = track*32+(sector-1)，CF_LBA = 16384+linear/4；READ 直读+抽 128 字节，
  WRITE 读-改-写。汇编 0 错误，跳转表在 EE00h，整个 BIOS 1714 字节（EE00h-F4B1h），
  DPB（AL0/AL1=0xF133=allvec）与 disk header 已验证正确。

## 重新构建

```powershell
# 首次（或工具链/源码缺失时）：自动下载汇编器 + 克隆源码
powershell -ExecutionPolicy Bypass -File CPM\build.ps1 -Setup

# 日常：构建 CCP/BDOS/CBIOS/控制台测试（默认 P1 布局 origin）
powershell -ExecutionPolicy Bypass -File CPM\build.ps1

# 构建并运行控制台和 CP/M 启动、文件读写、暖启动测试
powershell -ExecutionPolicy Bypass -File CPM\build.ps1 -Test
```

产物在 `CPM/build/`：`ccp.bin`、`bdos.bin`、`cbios.bin`、`console_test.bin`（及 `.p`/`.lst`）。
默认 origin 为 P1 布局（CCP `0d800h`、BDOS `0e000h`），可用 `-CcpOrigin`/`-BdosOrigin` 覆盖。

## 软件库模拟器

双击 [Run-Library.cmd](Run-Library.cmd) 启动独立的 104 MiB 镜像。原单盘入口保留。
在 A> 输入 `TYPE START.TXT` 查看盘符。每个盘的 `USER 0` 下都有 `INDEX.TXT`。
例如输入 `B:`、`USER 0`、`TYPE INDEX.TXT`，然后用 `USER 1`、`DIR` 查看第二个目录。
切换盘符会保留当前用户号。模拟器内写入在退出时丢弃。

- A 盘 USER 0 输入 `SX`，输入任意非空用户名，试用 `ls`，以 `exit` 退出。USER 1 放源码和构建文件，USER 2 放 CP/M 2.2 工具。
- B 盘为游戏，C 和 L 为手册，D 和 E 为语言工具，F 为实用程序，G 为文字处理和商业软件，H 到 K 为系统资料。D 盘 USER 0 可运行 `MBASIC`，输入 `SYSTEM` 返回。
- 盘符和用户区对应源目录，8.3 文件名映射见 `build/library.csv`。仅跳过 _originals 和 .git 目录。其他平台的软件和 PDF 等按原内容存档。

更新软件后在仓库根目录运行以下命令。生成器会重建 `build/library.img` 和 CSV，使用独立的 LIBRARY BIOS。

```powershell
powershell -ExecutionPolicy Bypass -File CPM/build.ps1
python CPM/tools/build_library.py
python CPM/tools/test_library.py
```

## 一键启动模拟器

双击 [Run-CPM.cmd](Run-CPM.cmd)。脚本优先使用 `build/port_test.img`，缺少镜像时自动构建。
点击 GPU 画面后输入 `DIR`、`TYPE NOTE.TXT` 或 `HELLO` 并回车。F12 释放键盘。
底部 Console (SIO A) 仍可输入命令，CP/M 输出同时显示在两处。模拟器只修改内存中的 CF 副本，退出后不保存。

## 生成实机候选镜像

请使用单独的空闲 CF 卡。下面生成的是包含 MBR 的整盘镜像，写入会覆盖目标卡的分区表和前 10 MiB。
保留原系统卡，断电后换卡。仅复制 OS.BIN 无法安装保留在 FAT 分区外的 CP/M 卷。

在仓库根目录构建后运行以下命令。旧版镜像的文件块号与当前布局不兼容。

```powershell
python CPM/tools/make_cpm_cf.py --loader CPM/build/loader.bin --bios CPM/build/cbios.bin --ccp CPM/build/ccp.bin --bdos CPM/build/bdos.bin --put HELLO.COM=CPM/build/hello.bin --put ECHO.COM=CPM/build/echo.bin --put NOTE.TXT=CPM/testapps/note.txt -o CPM/build/port_test.img
```

1. 原系统卡留在读卡器外。用 USB 读卡器接入可覆盖的备用 CF 卡，核对容量和设备名。
2. 用 [USBImager](https://bztsrc.gitlab.io/usbimager/) 选择 `CPM/build/port_test.img` 和备用卡，启用 Verify，确认目标后按 Write。不要把镜像当普通文件复制到卡上。
3. 校验通过后安全弹出。若 Windows 提示格式化，取消。主板断电插卡，接 PS/2 键盘和显示器，再上电。
4. 等待 A>，输入 DIR、TYPE NOTE.TXT、HELLO。可选串口为 115200 8N1，回车仅发送 CR。
5. 验证持久化时，执行 HELLO 后紧接着执行 SAVE 1 COPY.COM。等 A> 返回且卡空闲后断电重启，执行 COPY，应再次显示 HELLO 的问候语。

## SamaruX —— CP/M 上的类 Unix shell

[SamaruX](https://github.com/MiguelVis/samarux)（Miguel I. García López / FloppySoftware，
GPL-2.0-or-later）是 CP/M + Z80 上的类 Unix shell：管道 `|`、重定向 `< > >>`、环境变量、
命令别名、命令行历史、批处理与流程控制（if/goto/read/exit）、内建 `man` 在线手册、
`ed` 小编辑器，以及 cp/mv/rm/grep/sort/... 等命令。上游用 MESCC（Small-C for Z80/CP/M）
编译，仓库里是预编译的 SX.COM / SX2.COM 与 *.X 外部命令。

两种形态：**SX2**（47 个命令全内建，SX2.COM 44 KiB，省盘）与 **SX**（17 个内建 +
*.X 外部命令按需加载，SX.COM 23 KiB，省内存）。

### 安装与运行

`samarux/` 是第三方克隆，不入库（见 `.gitignore`）。一键脚本会自动获取并构建：

```powershell
CPM\Run-Samarux.cmd
```

或手动三步（先构建系统组件，再打包含 samarux 的 CF 镜像）：

```powershell
git clone --depth 1 https://github.com/MiguelVis/samarux CPM\samarux
powershell -ExecutionPolicy Bypass -File CPM\build.ps1         # CCP/BDOS/CBIOS/loader
python CPM\tools\make_samarux_cf.py -o CPM\build\samarux.img   # 镜像 = 系统 + samarux
python -m emulator --gui --mute --rom rom\bin\bootrom.bin --cf CPM\build\samarux.img
```

在 `A>` 下输入 `SX2` 或 `SX` 启动 shell，按 `login:` 提示输入用户名进入；`exit` 返回 `A>`。
`make_samarux_cf.py` 把 SX.COM/SX2.COM、全部 34 个 *.X、PROFILE.SX/PROFCPM.SX、
samarux.man、BANNER.TXT、fortunes.txt、MANUAL.TXT 放上卷（48/128 目录项，约 115/1018 块）。

### 自动化测试

```powershell
python CPM\tools\test_samarux.py
```

在模拟器里依次启动两种 shell 并经 SIO 控制台验证：登录（profile 的
banner/if/exist/read/goto/env/alias/diralias）、echo、env、ls、cat、重定向 `>`、
管道 `|`、history、alias、SX 外部命令（cat.x 经 LoadPrl 装入 PRL）、exit 回 CCP。
当前全部 PASS。

### 已知限制（预编译二进制的 MESCC 运行时问题，非本 CP/M 移植的缺陷）

- **`man` 与读取 >16 KiB（跨 extent）的文件会挂起**：`cat`/`grep` 大文件、`man`
  （读 27 KiB 的 samarux.man）卡在 MESCC 运行时的 stdio 读循环。已用 CP/M 自带的
  `TYPE SAMARUX.MAN` 对照验证：BDOS 顺序读跨 extent 完全正常（27922 字节全部读出并
  返回 A>），卷布局与磁盘 BIOS 无误——这是 samarux 预编译二进制（MESCC stdio）自身的
  限制。单 extent（≤16 KiB）文件读写一切正常。彻底修复需用 MESCC 重新编译 samarux。
- **SX2 + 完整 33 行 PROFILE.SX 时 `mem` 诊断命令可能异常**：MESCC 把栈定在 E000h
  （取自 BDOS 向量 [0006]），堆紧跟 44 KiB 映像结尾（AC6Fh）向上、栈向下生长，完整
  profile 的批处理行分配后堆余量已很小。核心命令（echo/ls/cat/管道等）不受影响；
  映像更小、堆余量更大的 SX，或更短的 profile，可缓解。
- SX 的 `ls.x` 外部命令在bring-up 测试中偶发超时（同批 cat.x/ver.x 均正常）。
