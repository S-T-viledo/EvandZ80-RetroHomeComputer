# PLAYER 多媒体播放器

从仓库根目录运行 `python software/script/run_player.py`，脚本会挂载项目现有的板测文件和字库，启动模拟器并执行 `RUN /BIN/PLAYER.ZE`。加 `--mute` 可静音，加 `--sd 路径` 可指定 FAT32 镜像或只包含 8.3 短文件名的平铺目录。

也可以使用 `python -m emulator --gui --sd 路径`，进入 Shell 后手动执行 `RUN /BIN/PLAYER.ZE`。普通模拟器启动时默认不挂载 SD。

## 操作

- 启动时进入 SD 根目录。上下键选文件，Enter 打开，PgUp/PgDn 翻页，Home/End 跳到本页首尾，Backspace 返回父目录，R 刷新根目录，Esc 关闭窗口。
- Alt 打开 File 菜单，方向键选择 Open 或 Exit，Enter 确认。在播放界面也可按 O 打开，Q 退出。打开文件窗口会停止播放，因为浏览目录需要使用 SD 读卡器。
- P 停止，再按 P 从头重播。图片、视频全屏显示，Esc 可返回播放器。视频停止后底栏保留进度，播放结束后显示总时长。
- 播放音频时显示动态唱片。H 隐藏或恢复上下栏。进度按系统 100 Hz 时钟估算，总时长根据文件字节数四舍五入到秒。模拟器音频由主机声卡计时，模拟 CPU 速度不足时进度可能有偏差。

## SD 格式

媒体文件须连续存放，目录项位于 FAT32 根目录首簇。镜像中的子目录可浏览，受媒体接口限制，子目录和后续根目录簇中的媒体会标为 root only。文件均无头。

| 扩展名 | 内容 |
| --- | --- |
| .RGB | 640×480 RGB332 |
| .565 | 640×480 RGB565 小端 |
| .AV | 320×240 RGB332，15 帧/秒，每帧后跟 3200 个 PCM16LE 样本和 256 字节填充，共 163 个扇区 |
| .PCM | 48 kHz 单声道 PCM16LE，尾部补零至 4096 字节的倍数 |

## 构建与验证

执行 `python software/script/build_player.py` 生成 `software/bin/PLAYER.ZE`。构建脚本会预先计算唱片绘图命令。执行 `python software/script/test_player.py` 可运行无声整机回归，截图在 `tmp/player/`。测试检查媒体模式、播放位置、菜单、SD 导航、全屏切换和返回 Shell，不评估听感。
