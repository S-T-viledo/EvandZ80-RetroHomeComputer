# CF INTRQ / PIO PB4 / IM 2 验证

这是最终主板的无破坏性 CF 中断测试。硬件路径：

```text
CF INTRQ（高有效） -> 2N7002反相 -> /CF_INT（低有效） -> PIO PB4
```

PIO B工作在Mode 3，所有位为输入；中断条件为“OR、低有效”，只取消PB4的掩码。PB0～PB3以及PB5～PB7即使在未安装扩展板时悬空，也不会参与中断判断。

程序对CF执行软复位并启用8位PIO模式，然后连续执行`20h`（32次）`IDENTIFY DEVICE`。每次命令的数据块就绪都会产生一次真实CF中断。ISR读取PIO B并读取普通Status清除CF INTRQ；512字节IDENTIFY数据由主循环读取，不在ISR中传输。

## 使用

1. CF卡必须在断电状态下插入。
2. 确认主板H2的`/CF_INT`连接到IO板PIO PB4。
3. 运行`build.bat`，烧录`cf_interrupt_test.bin`。
4. 串口设置为`57600 8N1`、无流控。
5. 上电后无需输入。程序自动完成32次测试。

运行中会看到类似下面的行（数值均为十六进制）：

```text
cycle=01 ISR_PB=xx status=58 PASS
...
cycle=20 ISR_PB=xx status=58 PASS
```

`ISR_PB`的其他位可能因扩展板尚未安装而变化，只要每行都显示`PASS`即可；程序实际检查的是bit4在ISR入口必须为0。`status`常见为`58`，不同CF卡可带有其他无害状态位，程序只要求BSY/DF/ERR为0且DRQ为1。

通过时最后显示：

```text
PASS: 20h/20h CF interrupts received exactly once
PASS: PB4 low in ISR and high after Status read
CF INT HARDWARE TEST COMPLETE
```

这里的`20h`是十六进制，即32次。测试只执行IDENTIFY，不写CF介质。

## 失败判断

- `PB4 is low while ... idle`：重点检查Q1的G/S/D、R31/R32以及PB4接线。
- `command produced no PIO interrupt`且`PIO_B`的bit4为0：CF请求已经到达PB4，检查PIO初始化、IM2表和`CTC -> SIO -> PIO`菊花链。
- 同一错误中bit4为1：检查CF INTRQ、2N7002及H2到PB4线路。
- `PB4 stayed low after ISR read CF Status`：检查反相器、短路或CF中断未释放。
