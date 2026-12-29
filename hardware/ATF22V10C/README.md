# ATF22V10C（U18 / U19）

本目录严格对应 `ATF22V10C_GAL_pin_and_logic_spec_revised.md`：

- `GAL_MEM.pld`：U18；pin 23 是 PCB 未连接的 `ROM_DISABLED` 状态宏单元，不能改接到其他网络。
- `GAL_IO.pld`：U19；完整 A0-A7 译码。`C0h-FFh` 不选择任何普通外设，供 U18 的 ROM 禁用窗口使用。pin 19 是 `/EXT_CS`；pin 20 `RAM_BANK` 固定为低，令 RAM A16=0，只使用低 64 KiB。
- `GAL_MEM.wcp`、`GAL_IO.wcp`：可直接在 WinCUPL II 打开的工程文件；已经关联同名 `.pld` 和 `.si`。
- 同名 `.si`：WinCUPL 仿真向量；编译后生成 `.jed`、`.lst`、`.log` 等文件。

烧录前只使用本目录编译出的 `GAL_MEM.jed` 与 `GAL_IO.jed`。在 XGPro/T48 中选择实际芯片 **ATF22V10C，SOIC-24**；`g22v10` 仅是 WinCUPL 的逻辑器件标识。

验证要求：两个 `.si` 均须通过，`.log` 无 error/warning，且复查 `.lst` 的引脚表。U18 的状态位在 `CLK` 上升沿采样；软件必须在正常 I/O 写周期、地址 F0h（硬件实际响应 C0h-FFh）写入 D0=1。

已知的总线前提：本规范指定的 `IORD_N` / `IOWR_N` 方程依赖 Z80 的正常时序，即 `/RD` 与 `/WR` 不会同时为低。若外部故障或测试夹具能产生该非法组合，两条脉冲都会为低；若要在非法组合下也强制互斥，必须修改规格中的这两条指定方程后重新验证。

U18 revision 04 retains the PCB net name `NOT_WR`, but pin 16 is now a proper
data-direction signal: `RD_N & (IORQ_N # M1_N)`. It holds the CPU-to-system
direction before, during, and after writes, rather than reversing U32 at the
same rising edge as CF `/IOWR`. Reads and IM2 acknowledge remain system-to-CPU.
This change addresses intermittent CF write/restore failures while preserving
all memory mapping and ROM-disable behavior. Revision 04 additionally holds the
sole CPU/system U32 buffer enabled (`DATA_OE_N=0`), preventing OE deassertion on
the CF `/IOWR` rising edge. Direction control prevents read/write contention;
unselected devices and the Z80 data pins are tri-stated outside active cycles.
See `CF_WRITE_DIRECTION_FIX.md` for the hardware evidence, generated JED hash,
and the required CFTEST/metadata retest sequence.
