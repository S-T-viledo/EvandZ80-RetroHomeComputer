# 本机原生汇编器与链接器方案核查

日期：2026-10-10。目标：两个工具本身均用 Z80 汇编实现，能在现有机器上重建自身，再重建现有 OS/SHELL。

本文是实现前的源码调研与设计建议，不表示新工具已经实现、移植或通过实机测试。资源数字分为本机源码事实、参考仓库文件大小、作者说明和拟定预算。

## 1. 建议

优先采用**为现有 ABI 编写流式、分模块的 Z80 汇编器和链接器**。指令编码参考 Zealasm，表达式及重定位规则参考 ZSM4，链接器的模块扫描和记录解析参考 Tanren。首先以两个工具相互重建为验收目标，然后覆盖 OS/SHELL 的原始源码语法。

三个可选路线：

| 路线 | 内容 | 优点 | 主要代价 | 判断 |
| --- | --- | --- | --- | --- |
| A：专用流式工具 | 新写 ASM/LINK，直接接 RST 08h ABI，参考三个已核查的汇编源码项目 | 能从设计起控制 RAM、长符号、文件访问和自身语法 | 需要实现并验证编码、表达式和重定位 | 推荐 |
| B：改造 Zealasm | 复用或移植编码器，重写符号表、表达式、两遍汇编及对象输出，再写 LINK | 已有小型 Z80 编码器 | 现有架构不能直接自举，改造范围远大于 OS 接口 | 适合作为 A 的编码模块来源 |
| C：移植 ZSM4 | 替换 CP/M I/O，改符号结构、输出格式及内存布局，再配汇编 LINK | 有表达式、宏、条件汇编、重定位和自汇编验证流程 | 现成文件 22,400 字节，短符号限制深入数据结构，REL 也限制名字；I/O 假设不同 | 可行性需要先做移植原型，成本较高 |

Tatara/Tanren 提供完整工具对的汇编源码，但依赖 mapper RAM。直接移植到本机意味着重做内存管理和链接输出架构，暂不列为优先路线。

## 2. 已核对的本机根基

核对文件：`z80-os/common/{abi,formats,hw}.inc`、`kernel/src/{kernel,shell,app_exec,syscall,interrupts}.asm`、`kernel/src/fat16/{file,write,dir}.asm`，以及主板 GAL 说明。未分析现有 C 编写的编译器、汇编器和链接器实现。

### 内存和中断

- Z80 时钟 7.3728 MHz；ROM 关闭后是 64 KiB 平坦 RAM，核对的主板/ABI 未提供 CPU RAM 分页机制。
- `0000h–00FFh`：低地址向量；`0100h–0FFFh`：SHELL。
- `1000h–C3FFh`：应用程序和工作区，名义容量 `B400h = 46,080` 字节，即 45 KiB。
- `C400h–C7FFh`：应用栈，1 KiB；`C800h–CFFFh`：SHELL/内核调用栈。
- `D000h–FAFFh`：内核镜像；`FB00h–FFFFh`：内核运行状态。
- 当前 `app_exec_validate_header` 在 payload+BSS **等于** `B400h` 时也拒绝装载，因此申报的 payload+BSS 必须小于 46,080 字节；不需要为工具修改此判断。
- RST 08h 通过 A 选择服务，AF/BC/DE/HL 除约定返回值外不保留；IX/IY 保留。移植的 I/O 包装必须按此约定保存需要的状态。
- PS/2 ISR 使用备用寄存器组，工具运行代码不能用 EXX 或 EX AF,AF' 保存活跃状态。汇编器仍应能**编码**这些指令，编码支持和运行时使用是两回事。
- 应用不可通过嵌套 SYS_APP_EXEC 串起工具：执行接口非重入。ASM 和 LINK 返回 SHELL，由脚本顺序调用。

### 文件接口：直接影响架构

- CF 为 FAT16、8 位 PIO；内核提供一个顺序读句柄、一个顺序写句柄，没有 seek、追加或保存/恢复读句柄的公开服务。
- 打开另一输入文件会替换旧读状态。因此 INCLUDE 必须在应用侧保存文件路径和逻辑字节位置，返回父文件时重新打开并顺序跳过已处理部分。读取器还要处理已经预读但未消费的数据。
- 不可把内核私有文件状态拷贝出来当作第二句柄。
- 读、目录解析和写使用同一个 `FS_SECTOR_BUFFER`。写句柄逻辑上独立，不等于有独立的数据缓存。
- 部分输出还留在内核写缓冲时，如果读取文件或解析路径，缓冲内容可能被覆盖。输出必须在应用 RAM 中累积，每次向 SYS_FS_WRITE 交付完整的 512 字节块；最后不足一块时，应先完成所有输入操作，再写尾块并立即 CLOSE_WRITE。
- 输出 CREATE 应安排在开始本轮输入之前；已有输入缓存时，不能随意 CREATE 或调用目录操作。错误路径通过 ABORT_WRITE 丢弃未提交输出。
- 最终 ZE/OS 文件头位于 payload 之前，但写接口不能回头补头。LINK 必须先计算重定位后 payload 的长度和 CRC，再重放对象文件写入最终文件。

### SHELL 和格式

- RUN 执行 `.ZE` 或 `.SH`；应用通过 SYS_APP_GET_ARGS 获取参数，通过 SYS_FS_GET_CWD 获取继承目录。
- Shell 脚本上限 1024 字节、物理行上限 63 字符，不支持嵌套 SH。多模块构建应使用简短相对路径；项目过大时，可由用户依次 RUN 若干脚本，或另写一个调用自包含构建逻辑的应用。不能假设脚本可任意增长或递归。
- 成功/失败必须用 SYS_APP_EXIT_STATUS 返回，否则构建脚本无法可靠停止。
- ZE 是 16 字节 Z8AP 头加 payload；OS.BIN 是 16 字节 Z8OS 头加 payload；SHELL.BIN 是 raw。
- CRC 是 CRC-16/CCITT-FALSE，初始值 FFFFh、多项式 1021h。文件头、装载地址及入口偏移必须按现有格式生成。
- Kernel 原始入口文件使用 `ORG 0`、`PHASE D000h`、`DEPHASE`；SHELL 使用 `ORG 0100h`。LINK 的目标地址与它自己的 RAM 缓冲地址必须分开，不能把内核输出写进正在运行的 D000h 内核区。

## 3. 网上源码依据

已下载以下三个参考仓库到主机临时目录并检查相关源码。链接固定到本次检查的提交，避免日后版本变化。

### Zealasm：小型指令编码器

仓库：[Zeal8bit/Zealasm](https://github.com/Zeal8bit/Zealasm/tree/bc727ec911e46c17de463496cb49f7e264204c0b)，Apache-2.0。

- [README](https://github.com/Zeal8bit/Zealasm/blob/bc727ec911e46c17de463496cb49f7e264204c0b/README.md)：作者说明编译后代码小于 6 KB、支持官方 Z80 指令；这是作者说明，本次未重建测量。
- [parser.asm](https://github.com/Zeal8bit/Zealasm/blob/bc727ec911e46c17de463496cb49f7e264204c0b/src/parser.asm)：解析和编码例程。
- [main.asm](https://github.com/Zeal8bit/Zealasm/blob/bc727ec911e46c17de463496cb49f7e264204c0b/src/main.asm)：先生成整个 RAM 输出，再修补标签引用，最后写文件。不是“重读源码两遍、边读边输出”的架构。
- [data.asm](https://github.com/Zeal8bit/Zealasm/blob/bc727ec911e46c17de463496cb49f7e264204c0b/src/data.asm)：16 字节名字字段、固定上方堆区，并假设原平台栈在 FFFFh。

限制：README 明示无宏/defines、无常量表达式；标签只有 16 字符。自身源码却使用 INCLUDE、DEFC、SECTION、EXTERN、PUBLIC、MACRO、DEFVARS 等主机汇编语法。因此不能把“用汇编写成”直接当成“能汇编自己”。本机 OS 的长标签、EQU 和 `DEFS GPU_COLUMNS * GPU_ROWS,0` 等也超出其现成功能。

可取部分：指令分类、寄存器及操作数解析、编码例程。需要独立覆盖指令边界和错误输入，不能只因 README 声称全指令支持就当作本机已验证。

### ZSM4：原生可重定位汇编器

仓库：[hperaza/ZSM4](https://github.com/hperaza/ZSM4/tree/96a9ac1081172e1c08291521b77d2a715ec59c8b)，GPL-2.0-or-later，以源码文件头为准。

- [Makefile](https://github.com/hperaza/ZSM4/blob/96a9ac1081172e1c08291521b77d2a715ec59c8b/Makefile)：使用 ZSM4 汇编各模块，调用 DRLINK 链接；selftest 再用生成的新 ZSM4 汇编自身并比较二进制。这说明有自汇编验证流程，不能据此声称其自带了链接器源码。
- [eval.mac](https://github.com/hperaza/ZSM4/blob/96a9ac1081172e1c08291521b77d2a715ec59c8b/eval.mac)：表达式计算。
- [genrel.mac](https://github.com/hperaza/ZSM4/blob/96a9ac1081172e1c08291521b77d2a715ec59c8b/genrel.mac)：REL 位流编码、段相对地址和外部引用链。
- [cpmio.mac](https://github.com/hperaza/ZSM4/blob/96a9ac1081172e1c08291521b77d2a715ec59c8b/cpmio.mac)：CP/M 平台入口、文件、INCLUDE、缓冲和内存顶部判断，需替换。
- [zsm.inc](https://github.com/hperaza/ZSM4/blob/96a9ac1081172e1c08291521b77d2a715ec59c8b/zsm.inc) 的 `IDMAX=15`；[symbols.mac](https://github.com/hperaza/ZSM4/blob/96a9ac1081172e1c08291521b77d2a715ec59c8b/symbols.mac) 将 flags/length 各放在四位内，超长名字的剩余字符被跳过。因此支持本机长名字需要改结构和算法，不能只改一个常量。

本次 `git ls-tree -rl` 测得仓库 `bin/zsm4.com` 是 **22,400 字节**。这是 CP/M 版本文件大小，不能等同于移植后运行时总 RAM。其内部名字长度与 REL 导出名字长度还有各自限制：I/O 默认导出 6 字符，选项支持有限范围，并不解决本机长名字问题。

README 写 4.6，而检查的 `zsm.inc` 写 VER=47；本报告以提交和实际文件为依据。

### Tatara/Tanren：汇编器和 linker 都有汇编源码

仓库：[javilm/tatara](https://github.com/javilm/tatara/tree/d5d106bb1df79b6e3a36cf1abb813a472d3e234c)，Apache-2.0。

- [README](https://github.com/javilm/tatara/blob/d5d106bb1df79b6e3a36cf1abb813a472d3e234c/README.md)：作者说明两个工具在 MSX 上构建自身；要求 MSX-DOS2/Nextor 和 mapper，较大项目推荐 512 KB。
- [tanren.as](https://github.com/javilm/tatara/blob/d5d106bb1df79b6e3a36cf1abb813a472d3e234c/tanren/tanren.as)：第一遍收集段和符号，第二遍装入并修补镜像。
- [lobj.as](https://github.com/javilm/tatara/blob/d5d106bb1df79b6e3a36cf1abb813a472d3e234c/tanren/lobj.as)：对象记录读入、长度检查、字符串解析，可作为本机顺序记录解析的参考。注释说 forward-only，实际跳过记录还调用 `_SEEK`，本机需要改成读入丢弃。
- [lseg.as](https://github.com/javilm/tatara/blob/d5d106bb1df79b6e3a36cf1abb813a472d3e234c/tanren/lseg.as)、[lsym.as](https://github.com/javilm/tatara/blob/d5d106bb1df79b6e3a36cf1abb813a472d3e234c/tanren/lsym.as)：段布局和全局符号。
- [limg.as](https://github.com/javilm/tatara/blob/d5d106bb1df79b6e3a36cf1abb813a472d3e234c/tanren/limg.as)：把输出镜像放在 mapper 中，按 4 KB 分块，仍保留完整输出。这部分不适合照搬。

本次仓库文件大小：`build/tatara.com` **30,978 字节**；`build/tanren.com` **13,314 字节**。符号表、宏文本和镜像另外依赖 mapper；这些 COM 文件大小不能作为本机 RAM 可行性的证明。本次没有复现其 MSX 自举。

附带核查了 Ho-Ro/CPM3 的构建资料。找到 DRLINK 二进制，但没有由此次核查找到相应 linker 源码，因此不把 DRI LINK 列为已经拿到汇编源码的可移植方案。M80/L80 的历史存在同样不能替代源码和资源核查。

## 4. 推荐路线 A 的实现边界

### 汇编器

1. 文件流式读取，应用侧有 512 字节输入/输出缓冲；不把整份源码、整份输出和所有修补点同时留在 RAM。
2. 第一遍统计位置、定义符号和段大小；关闭并重开输入，第二遍解析并输出对象记录。后向/前向标签均支持。影响布局的 DEFS/ORG/条件表达式需要在第一遍可确定；不同遍数位置不一致必须报 phase error。
3. 名字完整比较，建议上限 63 字符，超长报错，禁止截断。变量长度名字池加紧凑符号项、哈希桶。名字、符号项和桶都计入 RAM。
4. 标准 Z80 指令，EQU、DEFB/DB、DEFW/DW、DEFM/DM、DEFS/DS；支持逗号列表、填充值、字符/字符串、十六进制和 `$` 当前逻辑地址。
5. 表达式至少支持括号、正负号、加减乘除，以及现有源码实际使用的运算。可重定位表达式保留段归属：同段标签相减成为绝对数；标签加常量仍是相对值；非法段组合显式报错。
6. INCLUDE、ORG、PHASE/DEPHASE，覆盖固定 OS/SHELL 原始语义；自己的模块增加 SECTION、PUBLIC、EXTERN。
7. 首版自身源码使用其已实现的语法，不依赖外部宏生成步骤。宏和丰富的条件汇编在自身闭环后按需求增加。

建议编译后代码及常量表目标约 12 KiB，首个可行性关卡上限 16 KiB；固定工作区目标不超过 4 KiB，其余应用 RAM 留给符号池及至少 2 KiB 余量。这些是预算，尚无新工具二进制可测。符号容量按实际名字总字节数计算，不能用短标签样例宣称可以构建完整 OS。

### 链接器与新对象格式

采用字节对齐、带版本及长度的记录格式，暂不背上 Microsoft REL 位流兼容的成本。中间格式由新工具自己定义，最终文件严格兼容现有 ZE/Z8OS/raw 格式。

- 保存模块段大小、PUBLIC 定义、EXTERN 名字/编号及内容记录。
- 内容按输出顺序表示为 literal bytes、段相对 word、external+addend word 等。**需要修补的内容就在对应输出位置表达**，而不是生成完整镜像后再回头 patch。
- 至少支持 16 位地址重定位。JR/DJNZ 使用有符号范围检查；首版自身模块优先使用模块内相对跳转，跨模块相对跳转若开放就必须由 LINK 做最终 REL8 检查。
- LO8/HI8 若进入支持语法，必须保留到最终地址确定后处理，不能把标签简单当 8 位常量。
- 已初始化段与 BSS 分离。BSS 位于 payload 之后，不写入 ZE；但原 OS/SHELL 源码的 `DEFS n,0` 保持原有输出语义，不擅自变成 BSS。
- 布局遍扫描所有模块，收集导出符号、确定 CODE/DATA/BSS 地址并检查重定义、未定义、溢出和地址范围。
- 无输出重放遍：解析重定位后的最终字节，计算 payload 长度、入口和 CRC。
- 写出重放遍：先写已知文件头，再顺序输出已重定位字节；raw 输出不加头。必要时为 CODE/DATA 分别重读模块，用额外 CF 扫描换取低 RAM。
- 不保存完整输出镜像，因此自举时 RAM 不需要同时容纳“正在运行的工具 + 另一个同样大的工具镜像”。
- 链接清单先读入有界应用缓存并关闭文件，之后依次打开 OBJ；不能保持清单读句柄并另开 OBJ。
- MAP 是另一个写文件。一个写句柄意味着它应在主输出完成后另行生成，不能和 ZE 同时流式写。
- 最终重放时复算 CRC，并在 CLOSE_WRITE 前确认一致；读取/链接失败用 ABORT_WRITE。使用独立 NEW 文件，禁止输出与输入同名。

LINK 的代码目标约 6–10 KiB，初始关卡上限 12 KiB；实际以包含工作区、模块表、全局名字池的内存图为准。扩展符号数量时优先分模块、限制导出；CF 符号溢写是后续选项，需要另行实现重放和性能控制。

## 5. 自举验收，按关卡投入

1. **编码与 I/O 关卡**：生成一次种子程序；在现有 OS ABI 下验证长符号、前向引用、IX/IY displacement、JR/DJNZ 的 -128/+127 边界、表达式和错误退出。特别测试读写交错、512 字节边界、最终尾块、INCLUDE 返回父文件位置。
2. **多模块链接关卡**：ASM 生成至少三个模块的 OBJ，LINK 解决 extern、addend、CODE/DATA/BSS 和入口。用独立参考结果验证 payload、CRC 和装载执行；还要验证重复导出、未定义、截断对象及空间越界会失败。
3. **工具闭环关卡**：种子 ASM0/LINK0 在 Z80 上构建 ASM1/LINK1；再用 ASM1/LINK1 构建 ASM2/LINK2。第二代必须逐字节一致，且新生成工具实际再次运行。记录最大 RAM、符号数、名字池字节数和栈余量。
4. **根基重建关卡**：覆盖原 OS/SHELL 的长标签、INCLUDE、EQU、DEFS 表达式和 PHASE。由新工具生成 OS.BIN/SHELL.BIN，并与固定参考镜像比较。模块包装和链接清单应作为可维护源码存在，构建时不依赖主机生成。
5. **实机关卡**：从 CF 运行新工具完成自身二次重建；验证工具返回 SHELL、脚本错误停止和输出读回。OS 启动替换在构建结果核实后另行安排。

首次种子可以用主机交叉汇编器产生；闭环完成后，新工具的源码到 OBJ、链接到 ZE/OS/raw、文件头与 CRC 都由本机执行。只会在本机汇编一个 HELLO，或只能重建 ASM 而 LINK 仍依赖主机，不算验收通过。

不要预先承诺成品大小或实机耗时。先测量小型编码器/I/O 原型和实际名字池，再决定进入完整实现；每个关卡都有可读回、可比较的产物。
