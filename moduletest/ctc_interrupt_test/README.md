# CTC、PS/2 键盘与 IM 2 中断验证

本目录对应《Z80 最终主板短期测试方案》的阶段 E，并按照最新原理图的真实连接修订：**PS/2 键盘不使用 PIO 自身中断**，而是由 CTC CH2 对键盘时钟逐位中断，ISR 从 PIO PA0 采样 DATA。

## 实际硬件连接

- SIO：`00h-03h`
- PIO：`04h-07h`
- CTC：`08h-0Bh`
- 键盘 CLK：PS/2 接口 → 74HCT14 反相器 → `CTC TRG2`
- 键盘 DATA：PS/2 接口 → `PIO PA0`
- 鼠标 CLK：PS/2 接口 → 74HCT14 反相器 → `CTC TRG3`
- 鼠标 DATA：PS/2 接口 → `PIO PA4`
- 菊花链：`+5V -> CTC_IEI`，`CTC_IEO -> SIO_IEI`，`SIO_IEO -> PIO_IEI`

HCT14 会把键盘原始时钟的下降沿反相成 TRG2 的上升沿，因此 CTC CH2 使用计数器模式、上升沿、时间常数 1；每个数据有效沿产生一次 IM 2 中断。PIO A 仅作为输入口读取 DATA，不开启 PIO 中断。

## 两种晶振版本

运行 `build_all.bat` 会同时生成：

- `build\18432\`：1.8432 MHz，SIO x64 对应 **28800 baud**；独立 CTC 测试中的 CH0 `/256`、TC=72 对应 100 Hz。
- `build\36864\`：3.6864 MHz，SIO x64 对应 **57600 baud**；独立 CTC 测试中的 CH0 `/256`、TC=144 对应 100 Hz。

烧录时按实际晶振选择对应目录中的 `.bin`。两种版本的 PS/2 CTC CH2 接收逻辑相同，区别主要是串口波特率。键盘 ROM 不启用 CH0。

## 测试 ROM

### 1. `ctc_tick_test.bin`

- 验证 CTC CH0、IM 2 表和周期中断。
- 正常时约每秒输出一次 `seconds=xxxx ticks=xxxx`。
- `ticks` 每次应增加 `0064h`，即十进制 100。

### 2. `sio_rx_interrupt_test.bin`

- 验证 SIO A 接收中断和 256 字节环形缓冲区。
- 连续发送 256-1024 字节，检查回显无丢失、无重复、无中断风暴。
- 回车后输出 `rx` 与 `dropped`；通过标准是 `dropped=00`。

### 3. `ps2_keyboard_ctc_test.bin`

- CTC CH2 每个键盘时钟有效沿进入一次 ISR，并读取 PIO PA0。
- 解析完整 PS/2 11 位帧：起始位、8 位 LSB-first 数据、奇校验、停止位。
- 1.8432 MHz 下，CTC CH2 ISR 只采样 PIO A、写入 256 字节队列并发布队列头；
  ISR 本体为 73T，连同 19T IM2 响应共 92T（约 49.9 us）。组帧、奇校验、
  计数和串口输出全部在主循环完成，主循环读取队列时不关闭中断。
- 主循环先清空 `FC00h-FCFFh` 原始位队列，把完整扫描码放入独立的
  `FA00h-FAFFh` 二级队列；只有原始位队列为空时才打印一行。这样串口输出
  不会在连续扫描码期间逐帧阻塞组帧处理。
- 键盘 ROM 不启用 CH0，避免 CH0 与 CH2 同时请求时延迟键盘采样；不完整帧
  由主循环的软件空闲计数丢弃并重新寻找起始位。
- 键盘 ROM 把 PIO PA0/PA1 保持为 DATA/CLK 输入，同时把 PA2/PA3 配置为
  输出高电平，明确释放 U25（74HCT07）对 KB_DATA/KB_CLK 的开漏下拉。
- 按键后输出原始 Set 2 扫描码，例如普通按键释放时通常会看到 `F0` 前缀。
- `errors` 应保持 `0000`。
- 若一直无输出，依次检查键盘供电、4.7 kΩ 上拉、DIN 引脚、HCT14 输出、TRG2、PIO PA0。

### 4. `ctc_sio_priority_test.bin`

- 验证实际使用的优先级 `CTC > SIO`。
- 按提示先发送一个串口字节，然后立刻按键盘按键。
- CPU 在触发窗口内保持 `DI`，让 SIO 和 CTC CH2 请求同时挂起，再执行 `EI`。
- 通过输出为 `ISR log=01,02 PASS`，其中 1=CTC CH2、2=SIO A。
- PIO 在键盘路径中不产生中断，因此不再伪造不存在的 PB0 按键测试。

## 构建命令

```bat
build_all.bat
```

也可以只构建一种晶振：

```bat
build_all_18432.bat
build_all_36864.bat
```

单项脚本 `build_ctc_tick.bat`、`build_sio_rx_interrupt.bat`、`build_ps2_keyboard_ctc.bat` 和 `build_ctc_sio_priority.bat` 保留为默认 1.8432 MHz 的快速构建方式。

## 内存与中断约定

- IM 2 表位于 RAM `FE00h` 页，栈顶为 `FDF0h`。
- PS/2 原始采样队列位于 `FC00h-FCFFh`，与向下增长的栈不重叠。
- 已解析扫描码队列位于 `FA00h-FAFFh`，状态变量位于 `FB00h` 页。
- CTC 基向量为 `40h`：CH0=`40h`、CH1=`42h`、CH2=`44h`、CH3=`46h`。
- SIO 使用固定向量 `50h`。
- ISR 末尾使用紧邻的 `EI; RETI`；`EI` 延迟一个指令生效，因此不会在 ISR 内提前嵌套，并能在 `RETI` 完成后继续响应中断。
