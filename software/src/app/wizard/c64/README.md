# The Wizard of the Ages — Commodore 64 源码还原

从发布的 PRG 二进制完整还原的 6502 汇编源码。

原始游戏《The Wizard of the Ages》(VitoMind 2026) 以单个 PRG 文件发布
(`the-wizard-of-the-ages.prg`，42300 字节)。本目录中的 **`wizard.asm`** 是从该
PRG 逆向还原出的汇编源码——**重新汇编后与原始 PRG 逐字节完全一致**。

```
*** BYTE-IDENTICAL MATCH *** 42300 bytes
```

还原方法：PRG → 递归反汇编（跟踪 JSR/分支/NMI，区分代码与数据）→ 带标签的
`wizard.asm` → 用 `asm65.py` 汇编 → 与原始 PRG 逐字节对比。全部 9103 字节代码
（19 个代码区）、数据、字符串、标签、寻址模式均验证无误。

## 文件说明

| 文件 | 说明 |
|------|------|
| `the-wizard-of-the-ages.prg` | 原始 PRG（42300 字节，加载地址 $0801） |
| **`wizard.asm`** | **还原的汇编源码**（约 7000 行，含标签 / 注释 / `.text` 字符串） |
| `wizard_rebuilt.prg` | 由 `wizard.asm` 汇编出的 PRG（与原始逐字节一致） |
| `asm65.py` | 6502 汇编器：解析 `wizard.asm` → PRG（验证用） |
| `gen_asm.py` | 生成器：从 PRG 反汇编并生成 `wizard.asm` |
| `rec_disasm.py` | 递归反汇编器（结构分析用） |
| `verify.py` | 一键：汇编 + 与原始 PRG 逐字节对比 |

## 快速开始

```bat
python verify.py        :: 汇编 wizard.asm 并与原始 PRG 逐字节对比（推荐）
python asm65.py         :: 仅汇编，生成 wizard_rebuilt.prg
python gen_asm.py       :: （可选）从 PRG 重新生成 wizard.asm
```

`verify.py` 输出 `*** BYTE-IDENTICAL MATCH ***` 即表示还原正确。

## 内存地图（$0801 – $AD3A）

| 区域 | 内容 |
|------|------|
| `$0801–$080F` | BASIC 存根 `10 SYS 2064` |
| `$0810–$093A` | **init**：关中断、`$01=$34`、把 `$9D3B` 起 4KB 拷到 `$D000`、装 IRQ/NMI 向量、CIA2 定时、建指针表 |
| `$088B` | IRQ 处理（RTI） |
| `$08C6–$093A` | **字符串/图块打印引擎** `print_str`（从 `($06)` 取数据画到 `($08)`） |
| `$09CA–$0A07` | **NMI（光栅）处理** + `init_nmi`（光栅比较 `$FA`，帧计数 `$15`） |
| `$0A08` | `wait_frame` 等帧 |
| `$0A0F…` | 屏幕滚动等例程 |
| `$1069–$2A18` | 游戏逻辑（精灵、物理、碰撞、渲染等，多为 `sub_XXXX`） |
| `$2CA3–$2E57` | **main** 主循环 / 关卡流程 |
| `$3146–$3441` | **SID 音乐播放器**（3 旋律声部 + 鼓声部） |
| `$2B5D–$312D` | 游戏文本字符串（标题、说明、时代名、GAME OVER 等，已标为 `str_XXXX` + `.text`） |
| `$3442–$AD3A` | 数据尾部：音乐表/曲谱、精灵图、地图、各时代打包数据（约 30KB） |

## 主要系统

- **音乐播放器**（`music_init` / `music_tick` / `music_note` / `music_chan` /
  `music_drum`）：标准 SID 播放器，3 个旋律声部 + 1 个鼓声部，带 pattern /
  instrument / 音符频率表，由 NMI 每帧调用 `music_tick` 驱动。
- **打印引擎**（`print_str`）：从 `($06),y` 读取以 0 结尾的数据，绘制/拷贝到
  `($08),y`；支持控制码（负数字节）。
- **NMI 光栅中断**：`init_nmi` 设光栅比较值并在 NMI 中递增帧计数 `$15`、调用
  音乐与动画逻辑。
- **init**：启动时把 `$9D3B` 起的 4KB 数据拷到 `$D000`（`$01=$34` 下），随后
  清零零页、设置向量、初始化音乐表。

## 已识别的零页变量（部分）

| 变量 | 用途 |
|------|------|
| `$01` | CPU 内存配置（ROM / I/O） |
| `$02/$03`、`$04/$05` | 通用 16 位指针 |
| `$06/$07` | `print_str` 源指针 |
| `$08/$09` | `print_str` 目标指针 / 延迟参数 |
| `$15` | 帧计数器（NMI 中 `INC`） |
| `$63` | 音乐播放标志 |
| `$B900/$BA00` | 指针表（`init_tbl` 建立） |

## 关于汇编器

- 本仓库自带 **`asm65.py`**（纯 Python，无需安装），已验证可把 `wizard.asm`
  汇编成与原始 PRG 逐字节一致的 PRG。
- `wizard.asm` 采用**标准 6502 汇编语法**（`* = $0801`、标签、`.byte/.word/.text`），
  理论上也可用 ca65 / ACME / KickAss 汇编。本环境因权限/网络限制未能安装这些
  工具做二次验证；如需使用，ca65 需配合链接脚本输出 PRG，ACME 可直接输出。

## 说明与局限

- 源码由二进制逆向还原，**功能与原始程序完全等价**（字节级一致），但并非作者
  的原始工程：变量名 / 标签多为自动命名（`sub_XXXX`、`loc_XXXX`、`str_XXXX`），
  仅对已确认的系统（音乐、打印、NMI、main 等）赋予了可读名称。
- 数据区（精灵、地图、曲谱、打包数据）按原样以 `.byte` 保留，并附 ASCII 注释；
  清晰的文本已转为 `.text`。
- 游戏文本字符串（`str_XXXX`）可直接阅读，便于理解游戏内容。