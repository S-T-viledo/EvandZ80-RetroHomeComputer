# CompactFlash 8 位 PIO 读写测试

本项目对应主板 CF 端口：CS0=`10h-17h`，CS1=`18h-1Fh`。程序使用轮询，不使用 CF 中断或 DMA，所有 BSY/DRQ 等待都有有限超时。

CF-to-IDE 转接板应设为 **Master / Device 0**，对应 `hardware.inc` 中的 `CF_DRIVE_BASE=E0h`。如果硬件跳线固定为 Slave，则改成 `F0h` 后重新构建。

## 测试流程

1. 通过设备控制寄存器执行软复位并等待 BSY 清零。
2. 使用 `SET FEATURES EFh / feature 01h` 启用 D7-D0 上的 8 位 PIO 传输。
3. 执行 `IDENTIFY ECh`，读取 512 字节并打印型号和 LBA28 扇区数。
4. 读取测试 LBA `00001000h`，打印 CRC-16/CCITT-FALSE。
5. 等待串口确认；只有收到大写 `W` 才进入写测试。
6. 备份原扇区到 RAM，写入两遍 `00h-FFh` 模式，重新读取并逐字节比较。
7. 把原扇区写回，再次读取并逐字节验证恢复。

## 重要警告

写测试不是无风险操作。虽然程序会恢复原扇区，但如果写入后断电、复位或程序失败，LBA `00001000h` 可能保留测试图案。只可使用空白、可丢弃或已有完整备份的 CF 卡。需要更换专用测试 LBA 时，修改 `hardware.inc` 中的 `TEST_LBA_0..3`。

## 构建与预期输出

运行 `build.bat`，烧录 `cf_card_test.bin`，终端设置 28800 8N1。

只读阶段正常输出包含：

```text
8-bit PIO mode PASS
IDENTIFY PASS
model=[...]
LBA28 sectors=........
READ test LBA=00001000
READ PASS CRC16=....
```

在确认提示处发送 `W` 后，完整写测试的通过标志是：

```text
WRITE+READBACK PATTERN PASS
RESTORE+VERIFY PASS
CF TEST COMPLETE
```

任何失败都会打印 `STATUS` 和 `ERROR`，程序随后停止，不会无限等待。
