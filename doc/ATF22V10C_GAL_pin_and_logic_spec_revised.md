# ATF22V10C GAL 逻辑定义说明

> 目标器件：**ATF22V10C-10SU（SOIC-24）**  
> 编译目标：生成可供 XGecu T48 烧录的 **`.jed`** 文件  
> 推荐工具：**WinCUPL**  
> 本文用于向 Codex 说明两片 GAL 的引脚、有效电平、设计意图和建议实现方式。

---

## 1. 总体约定

### 1.1 信号命名

- 名称以 `/` 开头的信号均为**低电平有效**。
- 在 WinCUPL 中，建议把低有效信号写成无斜杠形式，例如：
  - 原理图 `/MREQ` → `MREQ_N`
  - 原理图 `/ROM_CE` → `ROM_CE_N`
  - 原理图 `/IORD` → `IORD_N`
- `_N` 后缀统一表示低电平有效，避免逻辑极性混乱。

### 1.2 Z80 总线信号关系

Z80 的总线控制信号均为低有效：

- `/MREQ`：存储器访问周期
- `/IORQ`：I/O 访问周期
- `/RD`：读周期
- `/WR`：写周期
- `/RESET`：系统复位
- `/M1`：机器周期 1；中断响应时常与 `/IORQ` 同时有效

最终原理图中不再生成独立的 `/MEM_RD`、`/MEM_WR`：

- ROM `OE#` 与 RAM `OE#` 直接接 Z80 `/RD`；
- RAM `WE#` 直接接 Z80 `/WR`；
- `/ROM_CE`、`/RAM_CE` 已经包含 `/MREQ` 与地址条件，因此非存储器周期不会误访问存储器。

GAL_IO 仍生成仅供 CF、显示协处理器及扩展接口使用的普通 I/O 读写脉冲：

```text
IORD_N = IORQ_N # RD_N # !M1_N;
IOWR_N = IORQ_N # WR_N # !M1_N;
```

其中 `#` 表示 OR，`&` 表示 AND，`!` 表示逻辑取反。

---

# 2. GAL_MEM：存储器译码与 ROM 禁用控制

## 2.1 器件

```text
Device: ATF22V10C
Reference: U18
Package: SOIC-24
Logical name: GAL_MEM
```

## 2.2 引脚定义

| SOIC 引脚 | 原理图网络 | WinCUPL 建议名称 | 方向 | 说明 |
|---:|---|---|---|---|
| 1 | CLK | `CLK` | 输入/时钟 | GAL 寄存器时钟，若使用内部 FLAG 寄存器则用于同步 |
| 2 | A7 | `A7` | 输入 | 地址线 A7 |
| 3 | A6 | `A6` | 输入 | 地址线 A6 |
| 4 | A14 | `A14` | 输入 | 地址线 A14 |
| 5 | A15 | `A15` | 输入 | 地址线 A15 |
| 6 | /M1 | `M1_N` | 输入 | Z80 M1，低有效 |
| 7 | /RESET | `RESET_N` | 输入 | 系统复位，低有效 |
| 8 | /MREQ | `MREQ_N` | 输入 | 存储器请求，低有效 |
| 9 | /IORQ | `IORQ_N` | 输入 | I/O 请求，低有效 |
| 10 | /WR | `WR_N` | 输入 | 写控制，低有效 |
| 11 | /RD | `RD_N` | 输入 | 读控制，低有效 |
| 12 | GND | — | 电源 | 地 |
| 13 | D0 | `D0` | 输入 | 数据总线 D0，用于写入 ROM 禁用控制位 |
| 14 | /ROM_CE | `ROM_CE_N` | 输出 | ROM 片选，低有效 |
| 15 | /RAM_CE | `RAM_CE_N` | 输出 | RAM 片选，低有效 |
| 16 | NOT_WR | `NOT_WR` | 输出给74HCT245 DIR引脚控制数据缓冲方向 |
| 17 | /DATA_OE | `DATA_OE_N` | 输出 | 数据总线缓冲器输出使能，低有效 |
| 18 | 未连接 | `NC18` | 未用 | 不分配逻辑 |
| 19 | 未连接 | `NC19` | 未用 | 不分配逻辑 |
| 20 | 未连接 | `NC20` | 未用 | 不分配逻辑 |
| 21 | 未连接 | `NC21` | 未用 | 不分配逻辑 |
| 22 | 未连接 | `NC22` | 未用 | 不分配逻辑 |
| 23 | 未连接 | `NC23` | 未用 | 不分配逻辑 |
| 24 | +5V | — | 电源 | 5V |

---

## 2.3 ROM/RAM 地址空间设计

### 上电或复位后的默认状态

- ROM 必须处于启用状态。
- ROM 映射在低地址空间，供 Z80 从 `0000H` 复位启动。
- RAM 映射在其余地址空间。
- 软件完成初始化并把启动代码复制到 RAM 后，通过一次指定的 I/O 写操作永久关闭 ROM，直到下一次复位。

### 建议的默认存储器映射

```text
0000H–3FFFH：ROM，复位后启用
4000H–FFFFH：RAM
```

关闭 ROM 后：

```text
0000H–FFFFH：RAM
```

对应地址判断：

```text
LOW_16K = !A15 & !A14
```

在 WinCUPL 中建议直接写入片选方程，不必额外定义物理输出。

---

## 2.4 ROM 禁用命令

根据当前设计，ROM 禁用条件为一次 I/O 写操作：

```text
/IORQ = 0
/WR   = 0
/M1   = 1
A7    = 1
A6    = 1
D0    = 1
```

也就是：

- 普通 I/O 写周期，而不是中断响应周期；
- I/O 地址满足 `A7=1, A6=1`；
- 写入数据的 `D0=1`；
- 满足条件后置位内部 `ROM_DISABLED` 标志；
- 标志保持为 1，直到 `/RESET=0`。

由于 GAL_MEM 只接入了 A7、A6，没有接入 A0–A5，因此该命令实际会响应：

```text
I/O 地址范围 C0H–FFH
```

也就是说，只要 A7、A6 都为 1，就会命中。若希望使用唯一端口地址，需要在硬件上继续引入更多低位地址线；当前硬件无法区分 C0H–FFH 内的具体端口。

### 防止误触发

必须同时判断：

```text
M1_N == 1
```

以免 Z80 中断响应周期中的 `/IORQ` 低电平被误认为普通 I/O 操作。

---

## 2.5 内部 ROM_DISABLED 状态位

建议使用 ATF22V10C 的一个**未外接输出宏单元**保存 `ROM_DISABLED`。例如可选用 pin 23 对应的宏单元作为寄存状态位，而 PCB 上 pin 23 保持未连接。不要把它描述成完全独立于输出宏单元的“纯内部寄存器”，以免 Codex 生成 ATF22V10C 无法实现的结构。

逻辑要求：

```text
复位时：
ROM_DISABLED = 0

满足 ROM 禁用写命令时：
ROM_DISABLED = 1

其他时间：
ROM_DISABLED 保持原值
```

建议使用器件时钟脚 1 的 `CLK` 作为寄存器时钟。

需要注意：

- 如果 `CLK` 是 Z80 系统时钟，I/O 写控制信号跨越多个时钟边沿，状态位可能在一个写周期中被重复写入，但由于是“只置位不清零”，通常没有影响。
- `/RESET` 应作为异步清零，或按 WinCUPL/ATF22V10C 支持方式实现复位。
- 如果 WinCUPL 对内部节点寄存器的语法有限，可以占用一个未接出的输出宏单元作为寄存器状态位。

示意逻辑：

```text
BOOT_WRITE = !IORQ_N & !WR_N & M1_N & A7 & A6 & D0;

ROM_DISABLED.D  = ROM_DISABLED # BOOT_WRITE;
ROM_DISABLED.AR = !RESET_N;
```

以上是逻辑意图，Codex 应按 WinCUPL 实际语法调整。

---

## 2.6 ROM 和 RAM 片选逻辑

### ROM 片选

ROM 仅在以下条件全部成立时选中：

- 当前是存储器访问；
- 地址位于 `0000H–3FFFH`；
- ROM 尚未被禁用。

逻辑含义：

```text
ROM_SELECTED =
    /MREQ == 0
    AND A15 == 0
    AND A14 == 0
    AND ROM_DISABLED == 0
```

低有效输出：

```text
ROM_CE_N = MREQ_N # A15 # A14 # ROM_DISABLED;
```

### RAM 片选

RAM 的建议逻辑：

- ROM 启用时，RAM 响应 `4000H–FFFFH`；
- ROM 禁用后，RAM 响应整个 `0000H–FFFFH`；
- 非存储器周期时 RAM 不选中。

逻辑含义：

```text
RAM_SELECTED =
    /MREQ == 0
    AND (
        ROM_DISABLED == 1
        OR A15 == 1
        OR A14 == 1
    )
```

低有效输出可写为：

```text
RAM_CE_N = MREQ_N # (!ROM_DISABLED & !A15 & !A14);
```

该式更直观：

- ROM 开启且位于低 16 KB 时，第二项为 1，使 `/RAM_CE` 保持高；
- 地址不在低 16 KB，或 `ROM_DISABLED=1` 时，存储器周期内 `/RAM_CE` 为低。

Codex 编译前必须通过真值表验证。

### 必须满足的互斥条件

任何时刻都不允许：

```text
ROM_CE_N == 0
AND
RAM_CE_N == 0
```

即 ROM 与 RAM 不得同时驱动数据总线。

---

## 2.7 DATA_OE_N

`/DATA_OE` 连接到图中 SN74HCT245 的 `OE#`。该缓冲器：

- A 侧连接 `CPU_D0–CPU_D7`；
- B 侧连接系统总线 `D0–D7`；
- `DIR` 连接 GAL_MEM 输出 `NOT_WR`；
- `OE#` 连接 `DATA_OE_N`。

Revision 04 将这颗主板唯一的 CPU/系统数据缓冲器持续使能：

1. 普通存储器读；
2. 普通存储器写；
3. 普通 I/O 读；
4. 普通 I/O 写；
5. IM 2 中断确认周期，此时 Z80 外设从系统总线向 CPU 提供向量。

不能用 `/WR` 同时控制 OE：CF 在 `/IOWR` 上升沿锁存数据，而 OE 同时关闭会
截断写后保持时间。总线合法驱动方由 DIR 和各外设片选决定；空闲时 Z80 数据
引脚和未选外设均为高阻。

推荐方程：

```text
DATA_OE_N = 'b'0;
```

验证：

| 周期 | RD_N | WR_N | IORQ_N | M1_N | DATA_OE_N |
|---|---:|---:|---:|---:|---:|
| 普通读 | 0 | 1 | 任意 | 任意 | 0 |
| 普通写 | 1 | 0 | 任意 | 任意 | 0 |
| IM 2 中断确认 | 1 | 1 | 0 | 0 | 0 |
| 空闲/刷新/取指 | 1 | 1 | 1 或 M1_N=1 | — | 0 |

其中中断确认周期的方向应为系统总线 → CPU。

---

## 2.8 NOT_WR / DATA_DIR 输出

图中已经明确：GAL_MEM pin 16 `NOT_WR` 接 SN74HCT245 的 `DIR`，不是存储器写脉冲。

74HCT245 的连接方向为：

```text
A 侧：CPU_D0–CPU_D7
B 侧：系统 D0–D7
```

按 74HCT245 的方向定义：

```text
DIR = 1：A → B
DIR = 0：B → A
```

原先使用 `NOT_WR = !WR_N`，但实机 CF 写测试表明该方程会在 `/IOWR`
上升沿同时反转 245 方向，导致写数据保持时间不稳定。PCB 网络名保留
`NOT_WR`，逻辑含义改为 `DATA_DIR`：

```text
NOT_WR = RD_N & (IORQ_N # M1_N);
```

结果：

- 普通写周期：`/RD=1`，方向为 CPU → 系统总线；
- 普通读周期：`/RD=0`，方向为系统总线 → CPU；
- 空闲时保持 CPU → 系统总线，Z80 数据引脚自身为高阻；
- 中断确认时 `/IORQ=0, /M1=0`，强制系统总线 → CPU 提供向量；
- 写周期结束时方向不会随 `/WR` 上升而反转，满足 CF 数据保持时间。

建议将网络和 WinCUPL 名称改得更明确，例如 `DATA_DIR`；即使 PCB 网络名保持 `NOT_WR`，文档中也应注明它是 245 的方向控制。

---

# 3. GAL_IO：I/O 地址译码

## 3.1 器件

```text
Device: ATF22V10C
Reference: U19
Package: SOIC-24
Logical name: GAL_IO
```

## 3.2 引脚定义

| SOIC 引脚 | 原理图网络 | WinCUPL 建议名称 | 方向 | 说明 |
|---:|---|---|---|---|
| 1 | A7 | `A7` | 输入 | I/O 地址 A7 |
| 2 | A6 | `A6` | 输入 | I/O 地址 A6 |
| 3 | A5 | `A5` | 输入 | I/O 地址 A5 |
| 4 | A4 | `A4` | 输入 | I/O 地址 A4 |
| 5 | A3 | `A3` | 输入 | I/O 地址 A3 |
| 6 | A2 | `A2` | 输入 | I/O 地址 A2 |
| 7 | A1 | `A1` | 输入 | I/O 地址 A1 |
| 8 | A0 | `A0` | 输入 | I/O 地址 A0 |
| 9 | /M1 | `M1_N` | 输入 | Z80 M1，低有效 |
| 10 | /WR | `WR_N` | 输入 | 写控制，低有效 |
| 11 | /RD | `RD_N` | 输入 | 读控制，低有效 |
| 12 | GND | — | 电源 | 地 |
| 13 | /IORQ | `IORQ_N` | 输入 | I/O 请求，低有效 |
| 14 | /SIO_CE | `SIO_CE_N` | 输出 | SIO 片选，低有效 |
| 15 | /PIO_CE | `PIO_CE_N` | 输出 | PIO 片选，低有效 |
| 16 | /CTC_CE | `CTC_CE_N` | 输出 | CTC 片选，低有效 |
| 17 | /CF_CS0 | `CF_CS0_N` | 输出 | CF 卡 CS0，低有效 |
| 18 | /CF_CS1 | `CF_CS1_N` | 输出 | CF 卡 CS1，低有效 |
| 19 | /DISPLAY_CS | `DISPLAY_CS_N` | 输出 | 显示控制接口片选，低有效 |
| 20 | /EXT_CS | `EXT_CS_N` | 输出 | 扩展槽片选，低有效 |
| 21 | /IOWR | `IOWR_N` | 输出 | I/O 写脉冲，低有效 |
| 22 | /IORD | `IORD_N` | 输出 | I/O 读脉冲，低有效 |
| 23 | 未连接 | `NC23` | 未用 | 不分配逻辑 |
| 24 | +5V | — | 电源 | 5V |

---

## 3.3 I/O 周期有效条件

普通 I/O 访问必须满足：

```text
/IORQ = 0
/M1   = 1
```

即：

```text
IO_CYCLE = !IORQ_N & M1_N
```

原因：

- Z80 在中断响应周期也会拉低 `/IORQ`；
- 中断响应时 `/M1=0`；
- 所有普通外设片选必须屏蔽 `/M1=0` 的周期；
- 否则可能在中断应答时错误选中 SIO、PIO、CTC、CF 等设备。

---

## 3.4 IORD_N 和 IOWR_N

建议逻辑：

```text
IORD_N = IORQ_N # RD_N # !M1_N;
IOWR_N = IORQ_N # WR_N # !M1_N;
```

解释：

- `/IORD` 仅在普通 I/O 读周期为低；
- `/IOWR` 仅在普通 I/O 写周期为低；
- 中断响应周期 `/M1=0` 时，两者保持高；
- 外设最好使用 GAL 输出的 `/IORD`、`/IOWR`，而不是直接使用 CPU 的 `/RD`、`/WR`。

---

## 3.5 外设片选原则

所有外设片选均应至少包含：

```text
/IORQ == 0
/M1   == 1
```

即：

```text
DEVICE_CE_N = IORQ_N # !M1_N # ADDRESS_MISMATCH
```

是否把 `/RD`、`/WR` 并入片选，取决于器件要求：

- 对 SIO、PIO、CTC，一般片选只做地址译码，读写由 `/RD`、`/WR` 或 `/IORD`、`/IOWR` 区分；
- 对 CF，`CS0/CS1` 通常只负责地址区间，读写由 `/IORD`、`/IOWR` 控制；
- 不建议把读写条件混进 `CE`，除非器件手册明确要求。

---

## 3.6 正式 I/O 地址表

GAL_IO 接入完整 A0–A7，因此按完整 8 位端口地址译码，不存在 80H 镜像。

| 地址范围 | 设备 | 片选输出 | 设备内部选择 |
|---|---|---|---|
| `00H–03H` | SIO | `/SIO_CE` | A1/A0 选择通道与数据/控制 |
| `04H–07H` | PIO | `/PIO_CE` | A1/A0 选择端口与数据/控制 |
| `08H–0BH` | CTC | `/CTC_CE` | A1/A0 选择 CH0–CH3 |
| `0CH–0FH` | 保留 | 无 | — |
| `10H–17H` | CF 主寄存器组 | `/CF_CS0` | A2–A0 选择 ATA 寄存器 |
| `18H–1FH` | CF 控制寄存器组 | `/CF_CS1` | A2–A0 选择控制寄存器/保留镜像 |
| `20H–2FH` | 显示协处理器 | `/DISPLAY_CS` | A0 可作命令/数据 DC，其他位供协议扩展 |
| `30H–3FH` | 保留 | 无 | 原声音区已取消 |
| `40H–7FH` | 扩展槽 | `/EXT_CS` | 扩展板自行二级译码 |
| `80H–BFH` | 保留 | 无 | — |
| `C0H–FFH` | GAL_MEM 启动控制窗口 | GAL_IO 不选任何设备 | 软件固定使用 `F0H` |

推荐集中定义匹配条件：

```text
SIO_SEL     = !A7 & !A6 & !A5 & !A4 & !A3 & !A2;
PIO_SEL     = !A7 & !A6 & !A5 & !A4 & !A3 &  A2;
CTC_SEL     = !A7 & !A6 & !A5 & !A4 &  A3 & !A2;

CF_CS0_SEL  = !A7 & !A6 & !A5 &  A4 & !A3;
CF_CS1_SEL  = !A7 & !A6 & !A5 &  A4 &  A3;

DISPLAY_SEL = !A7 & !A6 &  A5 & !A4;
EXT_SEL     = !A7 &  A6;
```

所有低有效片选都必须包含普通 I/O 周期条件：

```text
IO_CYCLE = !IORQ_N & M1_N;
```

例如：

```text
SIO_CE_N = !(IO_CYCLE & SIO_SEL);
PIO_CE_N = !(IO_CYCLE & PIO_SEL);
CTC_CE_N = !(IO_CYCLE & CTC_SEL);
```

其余设备同理。实际 WinCUPL 写法应以已验证可编译的极性表达为准。

---

# 4. 推荐的 WinCUPL 文件结构

建议生成两个独立文件：

```text
GAL_MEM.pld
GAL_IO.pld
```

分别编译为：

```text
GAL_MEM.jed
GAL_IO.jed
```

## 4.1 GAL_MEM.pld 骨架

```cupl
Name     GAL_MEM;
PartNo   00;
Date     2026-07-19;
Revision 01;
Designer Evander;
Company  Personal;
Assembly None;
Location U18;
Device   g22v10;

/* Inputs */
PIN 1  = CLK;
PIN 2  = A7;
PIN 3  = A6;
PIN 4  = A14;
PIN 5  = A15;
PIN 6  = M1_N;
PIN 7  = RESET_N;
PIN 8  = MREQ_N;
PIN 9  = IORQ_N;
PIN 10 = WR_N;
PIN 11 = RD_N;
PIN 13 = D0;

/* Outputs */
PIN 14 = ROM_CE_N;
PIN 15 = RAM_CE_N;
PIN 16 = NOT_WR;     /* 74HCT245 DIR */
PIN 17 = DATA_OE_N; /* 74HCT245 OE# */

/*
 * ROM_DISABLED:
 * Registered internal state.
 * Reset -> 0.
 * Set by normal I/O write when A7=A6=D0=1.
 */

/* TODO: use valid WinCUPL registered-node syntax */

/* Direction and buffer enable */
NOT_WR   = RD_N & (IORQ_N # M1_N);
DATA_OE_N = 'b'0;

/* ROM/RAM equations: implement with registered ROM_DISABLED state
 * and verify using truth table.
 */
```

## 4.2 GAL_IO.pld 骨架

```cupl
Name     GAL_IO;
PartNo   00;
Date     2026-07-19;
Revision 01;
Designer Evander;
Company  Personal;
Assembly None;
Location U19;
Device   g22v10;

/* Inputs */
PIN 1  = A7;
PIN 2  = A6;
PIN 3  = A5;
PIN 4  = A4;
PIN 5  = A3;
PIN 6  = A2;
PIN 7  = A1;
PIN 8  = A0;
PIN 9  = M1_N;
PIN 10 = WR_N;
PIN 11 = RD_N;
PIN 13 = IORQ_N;

/* Outputs */
PIN 14 = SIO_CE_N;
PIN 15 = PIO_CE_N;
PIN 16 = CTC_CE_N;
PIN 17 = CF_CS0_N;
PIN 18 = CF_CS1_N;
PIN 19 = DISPLAY_CS_N;
PIN 20 = EXT_CS_N;
PIN 21 = IOWR_N;
PIN 22 = IORD_N;

/* Normal I/O read/write strobes */
IORD_N = IORQ_N # RD_N # !M1_N;
IOWR_N = IORQ_N # WR_N # !M1_N;

/* Insert the formal address decoding from section 3.6. */
```

---

# 5. 编译和验证要求

Codex 生成 `.pld` 后，应完成以下检查。

## 5.1 编译

使用 WinCUPL 编译两个文件，确认：

- 无 syntax error；
- 无 pin conflict；
- 无 product-term overflow；
- 无 “pin cannot be registered” 一类错误；
- 输出生成 `.jed`；
- 器件确实为 ATF22V10C/G22V10 兼容目标，而不是 GAL22V10C 编程算法名称混淆。

> `.pld` 中的 `Device g22v10` 是 WinCUPL 的逻辑器件标识；烧录时 XGPro 中必须选择实际芯片 **ATF22V10C @SOIC24**。

## 5.2 GAL_MEM 真值表检查

至少验证：

1. 复位时 `ROM_DISABLED=0`。
2. `0000H–3FFFH` 存储器访问时，只选 ROM。
3. `4000H–FFFFH` 存储器访问时，只选 RAM。
4. 非 `/MREQ` 周期时 ROM/RAM 均不选。
5. 普通 I/O 写且 `A7=A6=D0=1` 后，`ROM_DISABLED=1`。
6. ROM 禁用后，整个 64KB 地址空间均由 RAM 响应。
7. 中断响应周期不得置位 `ROM_DISABLED`。
8. ROM 与 RAM 永远不能同时有效。
9. 再次复位后 ROM 恢复启用。

## 5.3 GAL_IO 真值表检查

至少验证：

1. `/IORQ=1` 时所有外设 CE、`/IORD`、`/IOWR` 均为高。
2. `/IORQ=0, /M1=0` 时所有普通外设 CE 均为高。
3. 普通 I/O 读时，仅命中设备的 CE 和 `/IORD` 为低。
4. 普通 I/O 写时，仅命中设备的 CE 和 `/IOWR` 为低。
5. 任一 I/O 地址只能命中一个设备，除非设计明确允许地址镜像。
6. 未分配地址不得误选任何设备。
7. CF 的 CS0、CS1 不得同时为低。
8. `/IORD` 与 `/IOWR` 不得同时为低。

---

# 6. 已确认的关键实现信息

1. GAL_MEM pin 16 `NOT_WR` 已确认连接 SN74HCT245 `DIR`；网络名保留，
   revision 04 实现 `NOT_WR = RD_N & (IORQ_N # M1_N)`，并固定使能 U32，
   以保证 CF 写保持时间。
2. SN74HCT245 A 侧为 CPU 数据总线，B 侧为系统数据总线。
3. Revision 04 的 `/DATA_OE` 固定为低，避免 CF 写锁存沿丢失数据保持时间。
4. GAL_IO 使用完整 A0–A7，正式地址表见 3.6 节。
5. `C0H–FFH` 由 GAL_IO 保持无片选，作为 GAL_MEM 启动控制保留窗口；软件固定写 `F0H`。

---

# 7. 给 Codex 的任务描述

可以直接把下面这段交给 Codex：

```text
请根据本文为两片 ATF22V10C 编写 WinCUPL .pld 文件。

要求：
1. 分别生成 GAL_MEM.pld 和 GAL_IO.pld。
2. 严格按本文引脚号分配，不得自行移动引脚。
3. 所有低有效信号统一使用 _N 后缀。
4. GAL_MEM 实现复位后 ROM 映射于 0000H–3FFFH、RAM 映射于
   4000H–FFFFH；收到普通 I/O 写周期且 A7=A6=D0=1 时置位
   ROM_DISABLED，之后 RAM 覆盖整个 64KB，直到复位。
5. ROM_DISABLED 必须使用寄存器宏单元保存，并防止中断响应周期误触发。
6. GAL_IO 的所有普通 I/O 访问必须加入 M1_N 屏蔽。
7. IORD_N = IORQ_N OR RD_N OR NOT(M1_N)。
8. IOWR_N = IORQ_N OR WR_N OR NOT(M1_N)。
9. 外设地址译码集中定义，避免魔法数字散落。
10. NOT_WR 作为 74HCT245 DIR，实现
    `NOT_WR = RD_N AND (IORQ_N OR M1_N)`；不得退回仅跟随 `/WR` 的方程。
11. DATA_OE_N 固定为低；合法驱动方向由 revision 04 的 NOT_WR/DATA_DIR 方程保证。
12. 使用本文 3.6 节的正式 I/O 地址表，不得另行猜测。
13. 提供 WinCUPL 可编译语法，并附最小测试向量或真值表。
14. 编译后输出 .jed，并报告宏单元、product term 和 pin 使用情况。
```
