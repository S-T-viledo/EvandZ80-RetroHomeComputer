# Tang Nano 20K 图形、音频与 TF 控制器

顶层为 `z80_gpu_unified_top`，器件为 GW2AR-LV18QN88C8/I7。直接烧录可使用 [Gowin 位流](../firmware/z80_gpu_unified.fs)。

## 构建与验证

在本目录执行 `gw_sh scripts/build.tcl`。工程从 `rtl/` 读取逻辑和字模，从 `constraints/` 读取引脚及时序约束。输出为 `impl/pnr/z80_gpu_unified.fs`。复用实机布局布线参数时，将环境变量 PLACE_OPT 和 ROUTE_OPT 都设为 1。

在 PowerShell 中运行 `./scripts/test_unified.ps1 -Bin C:\iverilog\bin`，按本机安装目录调整路径。仿真测试平台在 `sim/`。字模和网格生成器在 `tools/`，配套 [Z80 程序](../software/src/app/gpu/) 由主机交叉编译。

## Z80 端口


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


文本模式通过 40h–43h 操作字符和光标。图形模式下先检查 FIFO 空间，再向 46h 连续写入命令包。应用完成绘制后切换显示页。纹理网格使用 2Bh 命令，启用深度测试时每帧先以子命令 4 清空深度缓冲。深度缓冲占用 SDRAM 700000h–74AFFFh。

声音由七路音调和一路噪声混合，经 I²S 输出。TF 卡使用 SPI，读扇区后从 4Ch 顺序取数。中文字体文件使用 `assets/cjk/hzk16_gb2312.bin`，复制到 TF 根目录时命名为 HZK16.FNT。
