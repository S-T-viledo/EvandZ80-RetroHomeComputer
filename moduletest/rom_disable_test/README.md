# ROM disable 与全 RAM 映射测试

本项目验证 GAL_MEM 的粘滞 `ROM_DISABLED` 状态，以及硬件 RESET 后状态清零。

## 设计

- `rom_disable_ram.asm` 通过 z80asm `-r0xC000` 独立链接；构建后绝对地址操作数也实际重定位到 `C000h` 页。
- `build.bat` 先生成 RAM payload，再把它嵌入启动 ROM。
- ROM 阶段把 payload 复制到 `C000h` 并逐字节比较，然后跳到 `C000h`。
- RAM 阶段从高位 RAM 向 `F0h` 写入 `01h`，关闭 ROM；关断后的所有代码、字符串、栈和串口例程均在高位 RAM。
- 切换后验证 `0000h`、`2000h`、`4000h`、`8000h` 的写回。

## 构建与运行

运行 `build.bat`，烧录 `rom_disable_test.bin`。串口为 28800 8N1。

正常第一次启动应依次看到：

```text
C000 payload copy+compare PASS; jumping to RAM
[RAM@C000] ROM disable OUT completed
PASS: RAM works at 0000/2000/4000/8000
Press hardware RESET now; boot banner must return.
```

此时按主板硬件 RESET，不要断电。再次启动应增加：

```text
RESET PASS: ROM mapping and reset vector restored
```

如果关断后没有 `[RAM@C000]`，优先检查 GAL_MEM 的 BOOT_WRITE 条件和 `ROM_CE/RAM_CE`。如果按 RESET 后启动标志不回来，检查 GAL pin 7 `/RESET` 与内部异步清零。
