# CP/M 2.2 移植到 8-bits Z80 主机 —— 工作分析

> 目标机：Z80 @7.3728 MHz，Tang Nano 20K，64 KiB RAM，CF(FAT16)+SD(FAT32 只读)，
> SIO 串口 + PS/2 键盘 + 80×30 文本 GPU。冻结 Boot ROM 从 CF 根加载 `OS.BIN`。
> 本文回答两件事：CP/M 源码已经下载到哪些东西；接下来要做什么工作。

---

## 0. 结论速览（TL;DR）

1. **移植的核心工作量 = 给这块硬件写一个 CBIOS（Console BIOS + Disk BIOS）。**
   CP/M 的 CCP（命令处理器）和 BDOS（基本磁盘操作系统）是**硬件无关**的，
   原版汇编可以直接用；`.COM` 程序也硬件无关。真正绑定硬件的只有 BIOS 层。
2. **推荐技术路线**：Digital Research 原版 BDOS+CCP（`CPM/cpm22-asm`，已验证能
   汇编出与真实 CP/M 2.2 磁盘一致的二进制）＋ 自写 CBIOS ＋ CF 卡划出一块**原始
   分区**当 CP/M 卷 ＋ 借助冻结 ROM 的 `OS.BIN` 机制引导。
3. **磁盘是最难啃的部分**：CP/M 按 128 字节扇区/磁道-扇区几何寻址，CF 是 512 字节
   扇区的块设备。需要 BIOS 做 128↔512 扇区转换，并写一个主机侧格式化工具。
4. **全程可以在你现有的 Python 模拟器里点亮**，不必等实机。模拟器是"纯硬件"模型，
   README 明确写着"只要软件按同样方式访问硬件，就能跑任何 OS"。
5. **粗估**：到"串口控制台 + CF 磁盘 + 能跑 .COM"的可用状态，约 1.5–2.5 周专注工作量；
   GPU 文本控制台 + PS/2 键盘是额外的可选打磨。

---

## 1. 源码清单（已下载到本仓库）

| 位置 | 内容 | 用途 |
| --- | --- | --- |
| `CPM/cpm22-asm/bdos.asm` (67 KB) | DRI CP/M 2.2 **BDOS** 源码，8080 汇编，已重排为 Macro Assembler AS(`asl`) 语法，Eric Smith 2018 整理，含 2.2 Patch 01 | **直接可用**的 BDOS，验证过能汇编出真实二进制 |
| `CPM/cpm22-asm/ccp.asm` (26 KB) | DRI CP/M 2.2 **CCP** 源码，同上 | **直接可用**的 CCP |
| `CPM/cpm22-asm/Makefile` | 示例：`asl -D origin=9c00h` 汇编 BDOS、`origin=9400h` 汇编 CCP（"44k" 布局） | 汇编/链接参考 |
| `CPM/cpm-archive/manuals/cpm22-m.pdf` | CP/M 2.2 操作系统手册（含 **Interface Guide** 与 **System Alteration Guide**） | **写 BIOS 的权威规范** |
| `CPM/cpm-archive/manuals/CPMUserMan.pdf`、`cpm2-htm.zip` | 用户手册 / HTML 版手册 | 命令与文件格式参考 |
| `CPM/cpm-archive/source/cpm2-asm.zip` | `CPM22.ASM`(8080)、`CPM22.Z80`(Z80)、`READ.ME` —— 反汇编源码 | 交叉核对 / Z80 版参考 |
| `CPM/cpm-archive/source/cpm2-plm.zip` | 原始 **PL/M** 源码（56 个文件） | 溯源参考 |
| `CPM/cpm-archive/source/22srcimg.zip` | CP/M 2.2 源码磁盘镜像（2 个 raw IMG） | 参考真实系统盘布局 |
| `CPM/cpm-archive/source/cpm22pat.zip` | 补丁与应用笔记 | 参考 |
| `CPM/cpm-archive/source/asm80.zip`、`bdosplm.zip`、`cpm20src.zip`、`plm80s.zip` | ASM80 汇编器源码 / BDOS PL-M(含 MDS-800 BIOS) / CP/M 2.0 源码 / PL/M 编译器 | 深度参考 |
| `z88dk/ext/cpm/`（仓库已有） | Parag Patel 的**主机侧** CP/M 模拟器(`z80.c`)、mock BIOS(`bios.c`)、P2DOS 2.3+ZCPR1 镜像(`cpm.c`)、磁盘镜像工具(`cpmtool.c`)、示例盘 `A-Hdrive`/`B-Hdrive` | 主机侧跑 .COM 做软件试验；`cpmtool` 是磁盘格式参考 |
| `z88dk/include/cpm.h`（仓库已有） | BIOS 跳转表索引、BDOS 调用号、DPB 结构定义 | 快速查阅接口常量 |

> 许可提示：原版 CP/M 2.2 源码来自 Lineo 的**爱好者许可**（见 `cpm-archive/README.md`），
> 个人/ hobby 移植没问题；若要**分发**，可改用 `z88dk/ext/cpm/cpm.c` 里可自由再分发的
> P2DOS 2.3 + ZCPR1 作为 BDOS/CCP 替代。

---

## 2. CP/M 2.2 架构与"移植面"

CP/M 2.2 在 64 KiB 内存里分四层：

```
FFFFh ┌────────────────────────┐
      │  BIOS（硬件相关）       │  ← 唯一需要为这块板子重写的部分
      │  · 跳转表 17 项 × 3 字节 │
      │  · Console BIOS + Disk  │
      ├────────────────────────┤
      │  BDOS（硬件无关）       │  ← 原版汇编直接用
      │  文件/内存/控制台调度    │
      ├────────────────────────┤
      │  CCP（硬件无关）        │  ← 原版汇编直接用
      │  命令解析、加载 .COM    │
      ├────────────────────────┤
0100h │  TPA（.COM 程序运行区） │  ← 硬件无关
      │  栈向下生长             │
0000h └────────────────────────┘
```

**低 256 字节的固定契约**（`bdos.asm` 开头即定义，BIOS/引导必须维护）：

| 地址 | 含义 |
| --- | --- |
| `0000h` | 暖启动入口（`reboot`，通常 `jmp` 到 BIOS 的 WBOOT） |
| `0003h` | **IOBYTE**（`ioloc`）：把 CON/RPT/PUN/LST 路由到 TTY/CRT 等物理设备 |
| `0005h` | `jmp BDOS`（`bdosa`=`0006h` 是其地址字段）：所有 .COM 通过它进 BDOS |
| `0100h` | TPA 起点，.COM 加载到这里 |

**BDOS 调用 BIOS 的跳转表**（`bdos.asm` 第 68–84 行，`bios` 基址 + 3×n）——这就是
你要实现的 CBIOS 接口合同：

| 偏移 | 入口 | 职责 |
| --- | --- | --- |
| +0 | BOOT | 冷启动：加载系统道到内存 |
| +3 | WBOOT | 暖启动：重装 CCP/BDOS |
| +6 | CONST | 控制台状态（有键返回非 0） |
| +9 | CONIN | 读一个控制台字符 |
| +12 | CONOUT | 写一个字符到控制台 |
| +15 | LIST | 写字符到列表设备（打印机） |
| +18 | PUNCH | 写字符到穿孔机 |
| +21 | READER | 读字符从读带机 |
| +24 | HOME | 磁头归 0 道 |
| +27 | SELDSK | 选驱动器，返回 DPB 地址 |
| +30 | SETTRK | 设置磁道号 |
| +33 | SETSEC | 设置扇区号 |
| +36 | SETDMA | 设置 DMA 地址（.COM 的 I/O 缓冲区） |
| +39 | READ | 读一个扇区到 DMA |
| +42 | WRITE | 从 DMA 写一个扇区 |
| +45 | LISTST | 列表设备状态 |
| +48 | SECTRAN | 扇区转换（交叠/映射） |

> `bios` 基址在 `bdos.asm` 末尾由 `bios equ ($ & 0ff00h)+100h` 自动算出（紧跟 BDOS 之后
> 的 256 字节对齐地址）。**引导代码必须把 BIOS 放到 BDOS 期望的这个地址**，否则 BDOS
> 跳进垃圾。布局时要么按 BDOS 结束位置反推，要么显式覆盖 `bios` equate。

**硬件无关、可白嫖的部分**：BDOS、CCP、以及海量现成 `.COM` 软件（WordStar、Turbo
Pascal、dBASE-II、PIP、STAT、DDT、ASM 等，见 `z88dk/ext/cpm/README.md` 与
retroarchive.org）。移植完成后你就接上了整个 CP/M 软件生态。

---

## 3. 硬件映射分析（CP/M 需求 ↔ 本机端口）

端口定义以 `software/src/common/HW.INC` 为准。

### 3.1 控制台（CON / IOBYTE 路由）

CP/M 的"控制台"是逻辑设备，物理上可接串口或屏幕，由 IOBYTE（`0003h`）路由。本机有
三路可用：

| 物理设备 | 端口 | 现状 | 在 CBIOS 里的角色 |
| --- | --- | --- | --- |
| SIO 串口 A | `00h–03h`，115200 8N1 | 内核已驱动（`SIOCORE.ASM`/`SIOFMT.ASM`） | **首选 CON（TTY）**：最稳，先跑通 |
| GPU 文本控制台 | `40h–4Fh`，80×30、8×16 字形 | 内核已驱动（`GPU.ASM`），命令式（WRITE_CHAR/SET_CURSOR/CLEAR/SCROLL） | **CON（CRT）**：有真实显示，第二阶段做 |
| PS/2 键盘 | PIO `04h–07h` + CTC CH2 | 内核已驱动（`KEYBOARD.ASM`/`IRQ.ASM`，中断+备用寄存器） | CONIN 的按键来源 |

要点：
- **先串口、后屏幕**：第一版 CBIOS 的 CONST/CONIN/CONOUT 只接 SIO，最快点亮 `A>` 提示符；
  之后再加 GPU 文本输出和 PS/2 键盘，用 IOBYTE 切换。
- GPU 文本是**命令式 FIFO**（`46h` 推字节、`47h` 查状态），不是直接显存映射；CONOUT 要
  走 `GPU_CMD_WRITE_CHAR`/`GPU_CMD_SCROLL` 那套，注意 busy/pending 轮询。
- CP/M 标准控制台是 80×24，本机是 80×30；CONOUT 的滚屏/清屏按 30 行处理即可。
- LIST/PUNCH/READER 本机无物理设备：先做**空实现或转串口**，返回"就绪/忙"占位。

### 3.2 磁盘（CF 卡）—— 最难的部分

CP/M 2.2 的磁盘模型（`z88dk/ext/cpm/cpmdisc.h`、手册 DPB 章节）：

- **128 字节/扇区**，按"磁道号 + 扇区号"寻址（不是线性 LBA）。
- 典型几何：8 吋盘 77 磁道 × 26 扇区（256 KB）；5 MB 硬盘 64 扇区/道、2 KB 块。
- 盘上有**系统道**（引导道 + CCP/BDOS 所在道）、**目录道**、**分配位图（allocation
  vector）**，全部由 DPB（SPT/BSH/BLM/EXM/DSM/DRM/AL0/AL1/CKS/OFF）描述。
- BDOS 以 128 字节"记录"为单位读写，分配块 = `2^BSH` 个 128 字节扇区。

本机 CF 现实（`HW.INC`、`emulator/devices/compact_flash.py`）：

- CF 走 **8 位 PIO ATA**（`10h–17h`+`1Eh`），512 字节/扇区，LBA 块设备，当前被内核当
  FAT16 用。**已有可复用的驱动**：`software/src/common/CFPIO.ASM`、`CFWRITE.ASM`。
- SD/TF 走 FPGA 的 FAT32 **只读**接口（`4Ah–4Dh`），不能做可写 CP/M 盘，最多当只读 A:。

**两种落地策略**：

| 策略 | 做法 | 优劣 |
| --- | --- | --- |
| **A. CF 原始分区 + 扇区转换（推荐）** | 在 CF 上划一块**原始区域**（固定 LBA 起点的连续扇区，避开 FAT16 分区）当 CP/M 卷。CBIOS 把 (磁道,扇区) 映射成卷内线性 128 字节扇区号，再换算成 CF 的 512 字节 LBA：`CF_LBA = base + (cpm_sector / 4)`，`offset = (cpm_sector % 4) * 128`。读时取 512 字节切出 128 字节，写时读-改-写或整道缓冲。 | 简单、快、可写；需要主机侧格式化工具；与 FAT16 共存靠划分区 |
| B. FAT 文件当盘 | 把 CP/M 盘存成 CF 上的一个文件（如 `CPM.DSK`），BIOS 经 FAT 层随机读写 | 不用划原始区，但 BIOS 要实现 FAT 随机访问，代码量大、慢 |

> 128↔512 的换算也可以更省事：把 CP/M 卷的几何定义成 SPT 使 `SPT×128` 是 512 的整数倍
> （例如 SPT=26 时一道 3328 字节不是 512 倍数，需缓冲；若选 SPT=32 则一道 4096=8×512，
> 整道对齐，转换最干净）。**几何选型是 Phase 1 要定的关键参数。**

### 3.3 内存与启动

- 64 KiB 平坦 RAM（`4000h–FFFFh`，A16 接地），ROM 占 `0000h–3FFFh`，**写 `F0h`（D0=1）
  即可关 ROM**（`ROM_DISABLE_PORT`/`ROM_DISABLE_VALUE`）。CP/M 引导第一步就是关 ROM。
- 冻结 ROM 的固定行为：复位→RAM 自检→FAT16 校验→从 CF 根读 `OS.BIN` 到 `D000h`→
  CRC 校验→跳转。**它只认 `OS.BIN` 这个文件名和 FAT16**，这是引导集成的抓手（见 §4 D4）。
- 中断：本机 IM2、CTC>SIO>PIO、向量表 `FE00h`。CP/M 2.2 传统上**关中断或自管**；
  第一版 CBIOS 建议直接 `IM 1` + `DI`，最省心，需要时再开 100 Hz tick 给控制台计时。

### 3.4 可直接复用的现有代码

| 现有文件 | 复用价值 |
| --- | --- |
| `software/src/common/CFPIO.ASM`、`CFWRITE.ASM` | CF ATA PIO 读/写例程，CBIOS 磁盘驱动的地基 |
| `software/src/common/SIOCORE.ASM`、`SIOFMT.ASM` | SIO 初始化/收发，CBIOS 串口控制台的地基 |
| `software/src/kernel/KEYBOARD.ASM`、`IRQ.ASM` | PS/2 键盘扫描/中断逻辑，CBIOS CONIN 参考 |
| `software/src/kernel/GPU.ASM` | GPU 文本命令封装，CBIOS 屏幕控制台参考 |
| `rom/src/boot.asm`、`cf.asm` | 冻结 ROM 里的 FAT16 读取 + CF 引导代码，`OS.BIN` 引导器可借鉴其最小 FAT16 读 |

---

## 4. 关键设计决策（需要先拍板）

### D1. BDOS/CCP 用哪一套
- **推荐**：原版 DRI（`CPM/cpm22-asm`），最正宗、生态兼容最好，爱好者许可够用。
- **备选**：P2DOS 2.3 + ZCPR1（`z88dk/ext/cpm/cpm.c`），可自由分发，适合将来随硬件出货。
- 两者都通过同一 BIOS 跳转表工作，**先按原版做，切换成本很低**。

### D2. 汇编器
- `bdos.asm`/`ccp.asm` 是 **Macro Assembler AS（`asl`/`asz80`）** 语法，仓库里**没有**这个
  汇编器（`z88dk/bin` 只有 `z80asm`，语法不同，不能直接汇编）。
- **推荐**：下载 Macro Assembler AS 的 Windows 版（`asz80`），与源码语法完全匹配，且该
  源码已验证能汇编出真实二进制——这是"金标准"校验手段。
- **备选**：把源码改写成 `z80asm` 语法（中等工作量），或用板载 `ASM.ZE`（语法未必兼容
  8080 子集，需试验）。
- **Phase 0 第一件事**：装好汇编器，把 `bdos.asm`/`ccp.asm` 汇编出来，和 `22srcimg.zip`
  里的真实系统盘逐字节比对（除 6 字节序列号外应一致），确认工具链正确。

### D3. 内存布局（64 KiB 全接管示例）
系统占用约：CCP 2 KiB + BDOS 3.5 KiB + BIOS ~2 KiB ≈ 7.5 KiB。一个把系统顶到高处、
TPA 尽量大的布局（具体地址在 Phase 1 定稿）：

```
0000h  暖启动 jmp / IOBYTE(0003h) / jmp BDOS(0005h)
0100h  TPA 起点
0100h–DFFFh  TPA（约 56 KiB，足够跑绝大多数 .COM）
E000h–E7FFh  CCP（2 KiB）
E800h–EFFFh  BDOS（约 3.5 KiB）
F000h–F7FFh  BIOS（跳转表 + 代码）；bios equate 需对齐到这里
F800h–FFDFh  栈（向下生长）/ DMA 缓冲 / 磁盘缓冲
FFE0h–FFFFh  保留（IM2 向量表等，若开中断）
```
> 约束：TPA 必须从 `0100h` 连续到 CCP 之下；BIOS 必须落在 BDOS 的 `bios` equate 地址；
> `0000h/0003h/0005h` 三个向量由引导代码维护。布局一改，引导加载地址和 DPB 都要同步。

### D4. 引导方式（与现有内核共存）
冻结 ROM 永远加载 `OS.BIN`，所以 CP/M 必须通过 `OS.BIN` 这条路进来。三个选项：

| 选项 | 做法 | 评价 |
| --- | --- | --- |
| **(a) 独立 CP/M 版 OS.BIN（推荐先做）** | 写一个小的 `OS.BIN` 引导器：关 ROM→`IM 1`→设栈→用**原始 LBA** 从 CF 的 CP/M 卷读 BIOS/BDOS/CCP 到 §D3 地址→建 DPB→跳 CCP。完全替换内核 | 最简单、最干净，先把 CP/M 点亮；正常内核仍在仓库/另一张 CF 里 |
| (b) 双启动 OS.BIN | `OS.BIN` 读 CF 根的配置文件（或复位时按键）决定加载正常内核还是 CP/M | 共存好，但要维护一个菜单引导器，Phase 5 再做 |
| (c) Shell 命令跳转 | 现有 SHELL 加 `CPM` 命令，加载 CP/M 系统并跳过去（内核被覆盖，反正不再需要） | 集成度最高，但要处理内核占用 `D000h` 与 CP/M 系统冲突、以及用谁的 CF 驱动，最复杂 |

> **建议路线**：先 (a) 点亮 CP/M（用独立 CF 镜像，模拟器 `--cf` 切换），验证 CBIOS+BDOS+CCP；
> 再按需做 (b) 双启动。注意 `OS.BIN` 仍是 16 字节头 + `Z8OS` 魔数 + CRC 的 Z8AP 格式，
> 引导器要按 `frozen_boot_contract.inc` 的头格式打包。

### D5. 磁盘卷与格式化工具
- 在 CF 上给 CP/M 卷定一个**固定 LBA 起点和长度**（避开 FAT16 分区），写进 CBIOS 的 DPB。
- 写一个**主机侧 Python 工具**（参考 `z88dk/ext/cpm/cpmtool.c` 的格式定义）：格式化卷
  （写系统道/目录/位图）、往卷里 put/get 文件、ls 目录。这样 PC 上就能给 CP/M 盘灌软件。
- 系统道内容 = 引导道（含跳 BIOS BOOT 的代码）+ CCP + BDOS，由 Phase 0 汇编产物生成。

### D6. 控制台演进
- 阶段一：串口 CON（SIO），无屏幕，先出 `A>`。
- 阶段二：GPU 文本 CON + PS/2 键盘，IOBYTE 切 TTY/CRT。
- 阶段三（可选）：利用 GPU 图形/精灵做增强，或接 W5100S 网卡做 CP/M 网络（远期）。

---

## 5. 工作分解（阶段 / 产出 / 粗估）

| 阶段 | 任务 | 产出 | 粗估 |
| --- | --- | --- | --- |
| **P0 工具链** | 装 Macro Assembler AS(`asz80`)；汇编 `bdos.asm`/`ccp.asm`；与 `22srcimg.zip` 真实系统盘逐字节比对（除序列号） | 可信的 BDOS/CCP 二进制 + 汇编脚本 | 0.5–1 天 |
| **P1 布局与引导设计** | 定稿内存布局（D3）、CP/M 卷几何（SPT/BSH/BLM/DSM 等 DPB 参数）、CF 卷 LBA 起点；画引导流程 | 设计文档 + 常量头文件 | 0.5 天 |
| **P2 CBIOS·控制台** | 写 Z80 CBIOS 骨架：跳转表 17 项；CONST/CONIN/CONOUT 接 SIO；LIST/PUNCH/READER 占位；BOOT/WBOOT | 串口能出 `A>` 的最小 BIOS | 1–2 天 |
| **P3 CBIOS·磁盘** | 复用 `CFPIO.ASM`/`CFWRITE.ASM` 写 ATA 读写；128↔512 扇区转换；SELDSK/SETTRK/SETSEC/SETDMA/READ/WRITE/HOME/SECTRAN；DPB；引导道加载 | 能读写 CF 上 CP/M 卷的磁盘 BIOS | 3–5 天（最难） |
| **P4 主机格式化工具** | Python 工具：格式化 CP/M 卷（系统道/目录/位图）、put/get/ls 文件；参考 `cpmtool.c` | PC 上能给 CP/M 盘灌软件 | 1–2 天 |
| **P5 引导集成** | 写 CP/M 版 `OS.BIN` 引导器（Z8AP 头格式，关 ROM→原始 LBA 读系统→建 DPB→跳 CCP）；做独立 CF 镜像；后续可选双启动 | 上电进 CP/M | 1–2 天 |
| **P6 模拟器点亮** | 用 `python -m emulator --cf <cpm_cf>.img --stdio` 引导；调试器单步排查；迭代 P2–P5 | 模拟器里 CP/M 跑通 | 1–2 天 |
| **P7 实机点亮** | 烧测试 CF，实机引导；核对串口、磁盘时序（/WAIT、总线争用） | 实机 `A>` + 能跑 .COM | 1–2 天 |
| **P8 屏幕+键盘（可选）** | GPU 文本 CONOUT/滚屏/清屏 + PS/2 键盘 CONIN；IOBYTE 切 TTY/CRT | 脱机屏幕控制台 | 2–3 天 |
| **P9 软件生态（可选）** | 引入 PIP/STAT/DDT/ASM 等 .COM；试验 CP/M 目标 C 编译器（或改造自有 C80） | 应用开发能力 | 开放 |

**到 P7 的累计约 9–15 个专注工作日（≈2–3 周）**；P8 是体验打磨，P9 是长期生态。

---

## 6. 风险与开放问题

1. **汇编器语法**：`bdos.asm`/`ccp.asm` 依赖 `asl` 语法；若坚持只用仓库内工具，需把源码
   移植到 `z80asm`，是额外工作量。→ P0 先验证。
2. **128↔512 扇区转换的写放大**：写一个 128 字节扇区可能要读-改-写整个 512 字节扇区；
   几何若不与 512 对齐，性能与代码复杂度上升。→ P1 选对齐几何（如 SPT=32）规避。
3. **CF 卷与 FAT16 共存**：原始卷要避开 FAT16 分区，且不能破坏现有 `OS.BIN`/`SHELL.BIN`
   引导。→ 用独立 CF 镜像先验证，再谈共存。
4. **中断状态**：CP/M .COM 假设中断处于已知状态；本机内核用 IM2+100 Hz tick。CBIOS 必须
   明确设定 IM 模式并约定 .COM 退出时的状态，否则暖启动/控制台计时会出问题。
5. **GPU 文本是命令式 FIFO**：CONOUT 不是写显存，要走 `46h/47h` 命令流并处理 busy/
   pending/滚屏，比串口复杂。→ 放 P8，不阻塞主线。
6. **许可**：原版源码是爱好者许可；若将来随硬件分发，改用 P2DOS/ZCPR1（D1 备选）。
7. **SD 只读**：FPGA 的 SD 接口只读，不能做可写 CP/M 盘；可写盘只能靠 CF。

---

## 7. 建议的第一步（可立即开工）

1. **P0**：获取 `asz80`（Macro Assembler AS），按 `CPM/cpm22-asm/Makefile` 汇编
   `bdos.asm`（`origin=9c00h`）与 `ccp.asm`（`origin=9400h`），解包 `22srcimg.zip`
   比对二进制，确认工具链与源码无误。
2. **P1**：拍板 D1–D6（建议：原版 BDOS/CCP + `asz80` + §D3 布局 + 引导选项 (a) +
   CF 原始卷 + 串口先行），把 DPB 参数和卷 LBA 起点写成常量头。
3. **P2**：起一个 `CPM/bios/` 目录，写 CBIOS 骨架（跳转表 + 串口 CON），先在模拟器里
   让 BDOS/CCP 跑起来出 `A>`，再逐步加磁盘。

> 目录建议：`CPM/bios/`（CBIOS 源码）、`CPM/tools/`（主机格式化/打包脚本）、
> `CPM/build/`（汇编产物与 CF 镜像）。与已下载的 `CPM/cpm22-asm`、`CPM/cpm-archive`
> 并列，保持 CP/M 材料集中。