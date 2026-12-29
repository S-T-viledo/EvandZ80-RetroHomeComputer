# Tang Nano 20K 统一 GPU

[下一会话交接文档](docs/gpu-v2-handoff.md) 记录了 RGB565 竖纹修复、验收步骤和后续 2D / 3D 目标。

V2.0 在独立分支测试 640×480 RGB565。按 [上板验收说明](docs/unified-gpu.md) 准备 PHOTO.565 与新版 UNIFIED.ZE，按 5 看 16 位图，按 1 对照旧版。

当前基线为 `gpu-unified-v1.1`，硬件目标为改板主机 GW2AR-LV18QN88C8/I7。统一位流包含 HDMI 文本与中文绘制、2D、四路体素、图片、320×240 有声视频、独立 PCM 和三路方波加噪声。主机可直接切换应用。

## 默认构建

从本目录运行 PowerShell。Gowin 工程 `z80_gpu.gprj` 和 Tcl 使用相同的 25 份 Verilog 源码与两份约束。构建参数以 `scripts/build_unified.tcl` 为准，默认入口 `scripts/build.tcl` 调用它。

~~~powershell
"source scripts/build.tcl","exit" | & C:/Gowin/Gowin_V1.9.11.03_Education_x64/IDE/bin/gw_sh.exe
./scripts/test_unified.ps1
~~~

输出为 `impl/pnr/z80_gpu_unified.fs`。仿真使用 Icarus Verilog，可通过 `-Bin` 指定安装目录。四路体素回放另需传入匹配的 `-Commands` 和 `-Frame`，生成方法见 [Sunwell](docs/sunwell.md)。

## 上板和开发

- [统一版指南](docs/unified-gpu.md) 包含引脚、CF 应用、TF 媒体转换、声音与读回校验。
- [Z80 端口表](docs/port-map-v2.md) 定义 40h–4Fh 和光标命令。
- [统一顶层](rtl/z80_gpu_unified_top.v) 连接绘图、扫描、媒体、声音和 HDMI。
- [示例程序](tools/UNIFIED.C) 和 [转换脚本](tools/pack_unified.py) 使用统一版格式。

## 基线记录

v1.1 已实机确认冷启动中文、图片和视频正常。TF 根目录需放置 HZK16.FNT，详见统一版指南。v1 实机反馈确认第三版消除了图片和视频彩点。上一版连续读卡已解决视频伴音中断。清理前的完整工程见提交 `59ef1ef`。保留的 RTL 和板级约束与该提交一致。旧演示、实验和历史备份可从该提交单独提取。

实测版本文件的 SHA-256 如下。构建产物和个人媒体不随源码提交。

| 文件 | SHA-256 |
|---|---|
| unified-cjk-v1.fs | `457643396070e2f332703092d7dc2cd6f2e82b487315631cc1cfadefd6f51d9e` |
| unified-display-v3.fs | `00d3af3a74ddd155b599ae00f2a85ed8dd1e3db69422482751029e79906b7a77` |
| UNIFIED.ZE | `13a5d9aaa4a37f359968274467efde67de61e1ff3134026a1eee3a790280ff45` |
