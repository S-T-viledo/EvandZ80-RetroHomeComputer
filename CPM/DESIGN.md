# CP/M 移植 P1 设计定稿 —— 布局 / 磁盘几何 / 引导

> 本文是 P1（布局与引导设计）的定稿。常量以 [`bios/CPMCONF.INC`](bios/CPMCONF.INC)
> 为准（单一事实源）；主机工具用 [`tools/cpm_conf.py`](tools/cpm_conf.py) 解析同一文件。
> 上游分析见 [PORTING-ANALYSIS.md](PORTING-ANALYSIS.md)。

## 0. 已核实的硬件前提

- **RAM = 完整 64 KiB**（`emulator/core/bus.py`：`RAM_SIZE = 0x10000`）。ROM 占
  `0000h-3FFFh`，写 `F0h`（D0=1）禁用后 **RAM 占据整个 64 KiB**；`4000h-FFFFh` 恒为 RAM。
  （README 材质表"RAM 4000h-FFFFh"表述有误导，以 bus.py 为准。）
- ROM 禁用是粘滞位，直到复位才恢复（GAL_MEM）。
- CF：8 位 ATA PIO（`10h-17h`+`1Eh`），512 B/扇区，LBA 块设备。

## 1. 内存布局（已用试汇编验证）

```
0000h-00FFh  低向量：0000h 暖启动 jmp / 0003h IOBYTE / 0005h jmp BDOS
0100h-D7FFh  TPA（54 KiB）；栈自 D800h 向下生长（CCP 进入 .COM 时设 SP）
D800h-DFFFh  CCP（2 KiB）            origin = D800h
E000h-ED7Dh  BDOS（3453 B）          origin = E000h
ED7Eh-EDFFh  （填充 130 B）
EE00h-EE32h  BIOS 跳转表（17 × 3 B） BIOS_ORIGIN = EE00h
EE33h-FBFFh  BIOS 代码 + DPB + 位图缓冲 + 扇区缓冲
FD00h-FDFFh  PS/2 原始位环形缓冲
FE44h-FE45h  CTC2 的 IM2 中断向量
```

**验证**（`asl` 试汇编 + 查列表）：
- CCP@`D800h` → `ccp.asm` 的 `bdosl = $+800h = E000h` ＝ BDOS 实际地址 ✓
- BDOS@`E000h` → `bdos.asm` 的 `bios = (E000h+D7Dh & FF00h)+100h = EE00h` ✓

**关键契约**：`BIOS_ORIGIN` 不是自由选的，它由 BDOS 代码结束位置自动算出
（`bios equ ($ & 0ff00h)+100h`）。引导代码必须把 BIOS 跳转到表加载到 `EE00h`，
否则 BDOS 的 `call/jmp` 会跳进垃圾。改 BDOS origin 时 `BIOS_ORIGIN` 要同步重算。

> 构建：`build.ps1 -CcpOrigin d800h -BdosOrigin e000h`（P0 默认是 44k 布局，
> 最终布局用这组 origin）。

## 2. 磁盘几何（CP/M 卷）

CF 是 512 B 扇区块设备，CP/M 要 128 B 扇区 + 磁道/扇区几何。选型让两者整除对齐：

| 参数 | 值 | 说明 |
| --- | --- | --- |
| SPT | 32 | 每磁道 128 B 扇区数；1 磁道 = 32×128 = 4096 B = **8 个 CF 扇区**（整除，无交叠） |
| 块大小 | 2 KiB | BSH=4, BLM=15；每块 16 扇区，每磁道 2 块 |
| 卷大小 | 2 MiB | 扣除 3 条保留道后有 1018 块（DSM=1017） |
| 保留道 OFF | 3 | 道 0 = 引导道，道 1-2 = 系统道（存 CCP/BDOS/BIOS 镜像） |
| 目录 DRM | 127 | 128 个目录项（4 KiB = 2 块） |
| CKS | 32 | 每个目录扇区一个校验字节 |

**扇区换算**（BIOS 的 READ/WRITE 核心）：CP/M (磁道 t 从 0, 扇区 s 从 1) →
`linear = t*32 + (s-1)`；`CF_LBA = CPM_VOL_LBA + linear/4`；`偏移 = (linear mod 4)*128`。
读：取 512 B 切出 128 B 送 DMA。写：读-改-写整个 512 B CF 扇区（用 BIOS 区 512 B 缓冲）。

AL0/AL1 为 C0h/00h，保留目录块 0 和 1。DPH 偏移 14 存放 RAM 分配向量地址。

## 3. CF 卷位置与镜像布局

现有 `software/cf.img`（64 MiB）的 FAT16 分区占满全盘，**不能**直接塞 CP/M 卷。
CP/M 启动用一张**重新分区**的专用 CF 镜像：

```
LBA 0            MBR
LBA 1   - 16383  FAT16 分区（8 MiB）：放 OS.BIN = CP/M 引导器（冻结 ROM 只认这个）
LBA 16384 - 20479  CP/M 原始卷（2 MiB = CPM_VOL_LBA 起，4096 扇区）
LBA 20480+       未用（或扩 FAT16）
```

- 冻结 ROM 从 FAT16 根加载 `OS.BIN` → `OS.BIN` 即 **CP/M 引导器**（Z8AP 格式，
  16 B 头 + `Z8OS` 魔数 + CRC，见 `rom/src/frozen_boot_contract.inc`）。
- 引导器用**原始 LBA**（不经 FAT）从 CP/M 卷系统道读 BIOS/BDOS/CCP 镜像。
- 镜像构建工具（P5）：新建 `make_cpm_cf.py`，产出上述布局；不动现有 `make_cf.py`。

## 4. 引导流程

```
复位 → 冻结 ROM（0000h）：RAM 自检 → FAT16 校验 → 读 OS.BIN(CP/M引导器)到 D000h → CRC → 跳转
  ↓
CP/M 引导器（OS.BIN，运行于 D000h）：
  1. OUT (F0h),01h            关 ROM（此后整个 64 KiB 是 RAM）
  2. IM 1 / DI                设定中断状态（CP/M 约定，P2 细化）
  3. 设栈（D000h 区临时栈）
  4. 从 LBA 16384 读取 7 个扇区到 EE00h，跳入 CBIOS BOOT
  5. BOOT 清零 IOBYTE 和用户/驱动器字节，进入 WBOOT
  6. WBOOT 从卷内扇区 7 和 14 分别加载 BDOS 和 CCP，重建低向量并开启键盘中断
  7. 跳至 CCP（D800h）
  ↓
CCP 运行 → 打印 A> → 加载/运行 .COM（经 0005h 进 BDOS）
```

暖启动（WBOOT）从 CF 重装 BDOS 和 CCP，保留 IOBYTE 和用户/驱动器字节。

## 5. 控制台与 IOBYTE（P2 展开）

- CONST/CONIN 同时接受 SIO A 和 PS/2。CTC2 触发 IM2 中断，采样 PA0，前台校验 Set 2 帧并转换字符。
- CONOUT 同时送到 SIO A 和 GPU 80×30 文本屏，GPU 超时后保留串口。IOBYTE 暂不切换设备。
- LIST/PUNCH/READER：无物理设备，先空实现/转串口。

## 6. 留给后续阶段的开放项

| 项 | 阶段 | 说明 |
| --- | --- | --- |
| 系统道镜像格式（BIOS/BDOS/CCP 如何排布在卷上） | P4 | 格式化工具与引导器约定一致 |
| 引导器 Z8AP 打包 + 原始 LBA 读 CF | P5 | 复用 `CFPIO.ASM` 思路 |
| 栈/中断在 .COM 退出时的状态约定 | P2/P3 | 避免暖启动/计时问题 |
| 几何/卷大小可调参数化 | P4 | 2 MiB 是 bring-up 默认，可放大 |

## 7. P1 产出清单

- [`bios/CPMCONF.INC`](bios/CPMCONF.INC)：布局/几何/卷常量（单一事实源）。
- [`tools/cpm_conf.py`](tools/cpm_conf.py)：解析 .INC 的主机侧配置 + 扇区换算助手。
- 本文档。
- 验证：CCP/BDOS 在最终 origin 下汇编 0 错误，`bdosl`/`bios` 契约成立。

## 8. 文件读写与串口验证

BDOS 的 seek_dir 计算目录记录后直接进入 seek。目录和文件都由 seek 加上 OFF。
目录项存相对块号，卷内字节偏移为 12288 + 块号 × 2048。首个文件从块 2 开始，
对应卷内偏移 16384。BDOS 登录时扫描目录生成分配向量，盘上不存位图。
旧镜像使用绝对块号，需从原文件重新生成。

串口回车发送 CR。CRLF 多出的 LF 会被 CCP 视为按键，提前结束 DIR 和 TYPE。
tools/test_boot.py 按命令检查新增输出，并测试跨 16 KiB 的程序覆盖 CCP 后暖启动。
