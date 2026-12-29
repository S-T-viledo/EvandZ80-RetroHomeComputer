# 端口映射 v2（Tang Nano 20K 单板：GPU + 声音 + TF）

适用范围为统一主机顶层 `z80_gpu_unified_top`。

深度版对 2Bh 增加子命令 4 清深度，子命令 3 的参数 10 bit1 开启深度测试。49h 写 F8h、F9h 分别选择原 PSG 和四个扩展音调声部。详见[深度与声音说明](depth.md)。

2Bh 为顶点上传、索引、矩阵与透视绘制。2Ch 和 2Dh 为透明纹理半区。三者 len 均为 2。49h 在音调音量锁存后可用 A0h–B0h 选择波形。详见 [JET、SOLAR 与 PSG](sky.md)。

图形 FIFO 新增 [27h 实心三角形](triangle.md)。包头 27h 02h，随后是六个小端 16 位坐标 x0、y0、x1、y1、x2、y2 和一个 RGB332 色值，共 15 字节。

28h 和 2Ah 与 27h 等长，使用 16×16 纹理的两个半区。29h 00h 后跟纹理地址、RGB332 色值和保留字节 00h。先写入全部 256 个纹素，再提交纹理三角形。详见[坐标和取色规则](triangle.md)。

## 0. 约束

- 扩展板只引出 `/GPU_CS`（77）与 `A0–A3`，即 **40h–4Fh 共 16 个端口**；不再改板。
- 视频改为核心板板载 HDMI（TMDS 33/34、35/36、37/38、39/40），VGA 取消。
- 声音用核心板板载 MAX98357A（BCLK 56 / LRCK 55 / DIN 54 / PA_SD-EN 51）。
- TF 用核心板板载 microSD（SDIO 80–85，SPI 模式）。

## 1. 总表

| 端口 | 读 | 写 |
|---|---|---|
| 40h | GPU_STATUS | GPU_CMD（文本命令，兼容保留） |
| 41h | GPU_DATA | GPU_DATA |
| 42h | CUR_COL | CHAR / CUR_COL |
| 43h | CUR_ROW | CUR_ROW |
| 44h | GPU_MODE | GPU_MODE |
| 45h | GPU_PAGE | GPU_PAGE |
| 46h | CMD_FIFO free_lo | CMD_FIFO push |
| 47h | CMD_FIFO 状态 | CMD_FIFO 控制 |
| 48h | AUDIO_STATUS | AUDIO_INDEX |
| 49h | AUDIO_ECHO | AUDIO_DATA |
| 4Ah | SD_STATUS | SD_CMD |
| 4Bh | SD_ARG_PTR | SD_ARG |
| 4Ch | 只读扇区快照，读后自增 | 保留 |
| 4Dh | SD_RESULT | — |
| 4Eh | GPU_RESP_DATA | CURSOR_DATA |
| 4Fh | GPU_RESP_LEVEL | CURSOR_PTR（任意写=复位上传指针） |

40h–47h 的实现见 `rtl/host_bus_interface.v`。
光标与响应快照的访问方式见第 2 节。

## 2. GPU：光标与命令回读迁移

### 2.1 光标

旧实现通过 48h–4Fh 写 X/Y/CTL 并上传 1024 字节图像。v2 改为：

- **定位**：命令 FIFO 的 `0x11 CURSOR_POS`（1 个 5 字节字，len=0）：
  payload[23:0] 打包 `x[9:0]`(payload[9:0])、`y[8:0]`(payload[18:10])、
  `en`(payload[19])；即字节 3=x[7:0]，字节 4=y[7:0]，
  字节 5={4'b0, en, y[8], x[9:8]}。位置/使能仍按帧边界锁存（整帧原子）。
- **图像上传**：仍走端口——4Fh 任意写复位上传指针，随后向 4Eh 连续写
  1024 字节（32×32 行主序，`0x00` 透明），与旧接口一致。

实现要点：`0x11` 在 `host_bus_interface` 的 46h 字节流上、按 5 字节字边界
本地拦截，**不进入 63 MHz 命令 FIFO**（命令长度 5 的整数倍，组字对齐不受
影响），并直接驱动 `hw_cursor` 原有 strobe 接口。旧的 4Dh/4Eh 光标读回取消。

### 2.2 tag/retired 改为响应快照

`CMD_DONE` 上升沿锁存当前 `{tag[23:0], retired[15:0]}`（只保留最近一条，
语义与旧 tag/retired 寄存器一致：连续 `CMD_DONE` 覆盖）。顺序读：

```
4Eh 第1次读 = tag[7:0]
    第2次读 = tag[15:8]
    第3次读 = tag[23:16]
    第4次读 = retired[7:0]
    第5次读 = retired[15:8]
```

- 4Fh 读 = 响应快照剩余字节数（5..1；读完为 0）。
- 读空时 4Eh 返回 0x00。
- 40h bit6 仍为粘滞错误位（含响应逻辑内部错误）。

### 2.3 2D 滚屏和精灵扩展

以下命令写入 46h，按原有 5 字节分组。主机接口见 `software/hostlib/include/GPU.H`。11h 硬件光标仍采用屏幕坐标。

| opcode | len | 参数字节，按发送顺序 |
|---|---:|---|
| 12h SPRITE | 2 | dx、dy、可见宽、高各 u16le，源地址低 16 位 u16le，组合字节，透明键，行距低 8 位 |
| 13h SCROLL | 0 | x/4、y 低字节、y 高字节 |

- SPRITE 的组合字节低四位为源地址位 19..16，位 5..4 为原图行距位 9..8，位 7..6 为零。源是素材区内的字节偏移，可非对齐。行距范围为可见宽至 1023。底层地址按 20 位回绕，调用方需保证素材有效。旧 BLIT 和 BLIT_T 的对齐规则不变。
- `gpu_clip(l,t,r,b)` 限定后续 gpu_sprite 的半开裁剪矩形。主机用有符号坐标求交，源偏移增加跳过的行数乘原宽再加跳过的列数，全裁掉时不发包。硬件按原行距读取、按可见宽写入，保留透明键和边缘掩码。普通 FILL、文字等不受 gpu_clip 影响。
- `gpu_scroll(x,y)` 设置隐藏页的 RGB332 显示原点，x 为 0..636 的 4 像素倍数，y 为 0..479。翻页后屏幕 (u,v) 取页内 ((x+u)%640,(y+v)%480)，绘图坐标保持物理页坐标。横向旋转行 RAM 写入位置，纵向改变预取行。翻页前等待命令排空。退出图形模式清除两页偏移。媒体和 RGB565 旁路滚屏。4Ah 的 13h 仍为 RGB565 照片。

## 3. 音频与媒体

PIXEL3 新增只读命令 16h。4Ah bit3 就绪且 bit0 空闲时先写 00h 清参数，向 4Bh 顺序写入 32 位绝对 LBA 的四个字节（低位在前），再向 4Ah 写 16h。等待 bit0 清零，确认 bit2 无错误且 bit3 仍就绪，随后从 4Ch 连读 512 字节。超过末尾返回零。每次写 4Ah 会将读取指针归零，遇错丢弃快照。播放期间不要抢占卡。扇区数据使用独立双时钟缓冲，不走帧缓冲，不支持写卡。

48h、49h 控制三路方波和一路噪声。4Bh 连写 11 字节 FAT32 短文件名后，向 4Ah 写入 10h 显示图片、11h 播放视频、12h 播放 PCM、13h 显示 RGB565 图片。14h、15h 不带参数，分别选择 RGB565 和 RGB332 绘图页。1Fh 随时停止。4Dh 读回的高两位是媒体帧检查结果。位定义、文件格式和示例见 [统一版指南](unified-gpu.md)。
