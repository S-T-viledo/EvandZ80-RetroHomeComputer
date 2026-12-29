# 海湾双人赛 / RIVIERA GP

在 Windows 上双击本目录的 Run-Riviera.cmd，或在仓库根目录运行以下命令。需要本项目的 Python 模拟器环境、Pillow 和 Tk。脚本会生成独立的 FAT16 镜像，在模拟器中从 Shell 启动游戏，不写入现有 SD 或 CF 镜像。

```powershell
python software/script/run_riviera.py
python software/script/run_riviera.py --realtime
python software/script/run_riviera.py --test --image
```

默认模式按每秒 30 次换页的目标加速模拟，实际速度取决于电脑。--realtime 按 7.3728 MHz 调度，双屏渲染会明显变慢。车速和计时按每秒 30 个游戏步计算。测试模式用串口驱动两名玩家，检查暂停、两圈比赛、重玩、退出和 GPU 错误。截图和可选的 riviera.img 位于 tmp/riviera。

## 操作

空格开始或再赛，P 暂停或继续，R 重新开始，Q 或 Esc 退出。红车 W 加速、S 刹车、A/D 转向，蓝车使用方向键。远离护栏，利用赛道中间的空隙超车。圈长约 1856 米，两圈后按八车总排名比较两名玩家。

启动脚本通过串口发送双人按键状态，每名玩家一个字节，分别以 0x80、0x90 为基值，低四位从低到高依次代表油门、刹车、左、右。普通 Shell 按键只有按下事件，改用锁定油门、锁定刹车和短按转向，操作手感与启动脚本有区别。

## 部署与构建

将 software/bin 下的 RIVIERA.ZE 和 RIVIERA.DAT 一起复制到 CF 的同一目录。根目录下执行 `RUN RIVIERA.ZE`，放在 /GAMES 下则执行 `RUN /GAMES/RIVIERA.ZE`。本版使用 RIV3 资源格式，程序和数据文件需要同时更新。资源生成需要 Node.js 和支持可缩放默认字体的 Pillow，读取 host/race.js 的赛道采样。编译使用仓库中的 z88dk。

```powershell
python software/src/app/riviera/assets.py
python software/script/build_host.py software/src/app/riviera/RIVIERA.C software/bin/RIVIERA.ZE software/src/app/riviera/ATLAS.C
```

## 近景和车流

实机优化版使用 hardware-unified-v1 的 FPGA 网格命令 2Bh。游戏启动时将车身、玻璃、树木、楼房和桥墩上传到网格缓存，两名玩家共用模型。靠近分屏边界时改画简化轮廓，避免跨屏。车尾贴图保留尾灯、车牌、尾翼和排气管。约 14 米以外的车辆使用 16 档精灵，宽度从 8 到 38 像素，每档相差 2 像素。近车尾部用 12 档贴图。树冠、楼房、窗带、桥墩和拉索按距离逐帧投影，观众和指示牌使用分档精灵。终点门、方格旗和地面冲线标记逐帧投影，门上的文字单独缩放。第二圈冲线时锁定计时和名次，跟车镜头再滑行约 8 米。物体种类由赛道上的固定位置决定。道路和远景在相邻的曲率及坡度采样之间插值。汇编绘图例程先裁剪顶点，再直接向 GPU 提交三角形。

八辆参赛车之外最多有六辆共享交通车。前方约 115 米内没有其他车辆时，系统会尝试在约 108 米处的视野外放入较慢的车辆，并避开另一名玩家的可见范围。车速太低或距终点不足 110 米时不会为该玩家生成新车。近看时交通车带有黄色顶灯，追尾会减速，横向接触会挤开车辆。交通车不参与八车排名。

测试通过串口操作玩家并只读检查模拟器内存，验证交通车接近玩家、两人跑完两圈、八个名次不重复、无 GPU FIFO 错误，以及重玩和退出。输出目录中的 steering.png 展示双人转向和刹车，traffic.png 展示在赛道上遇到的交通车。forest.png 与 bridge.png 分别记录山林和桥段。



## CF 启动排查

旧版固定从 /BIN 打开资源，失败时 Shell 显示 RUN error 01。新版只读取程序同目录的配套资源。Shell 1.x 没有传递程序路径的系统调用，GAMEDAT.H 会只读识别 Shell 驻留的 RUN 命令和参数指针。若使用其他启动器或不同布局的 Shell，请先 CD 到游戏目录再运行。目录测试可执行 `python software/script/test_game_cf.py`。

## 性能测试

在仓库根目录执行 `python software/script/bench_riviera.py`。脚本只在临时模拟器中设置车群位置和初速，按系统时钟计算各场景连续 30 次换页的平均帧率。实机速度还受板卡时序影响。新版用 Z80 汇编处理车辆投影和碰撞初筛，复用模型变换。路面分为 19 段，缩短远景绘制距离，路边景物交错排列，简化近处终点门的方格。高速双屏测试中起跑和桥段约 20 FPS，山路约 19.75 FPS，终点段约 19 FPS。

双人长按使用当前内核 KEYBOARD.ASM 的 PS/2 原始位队列（FD00，写指针 FF14），不改系统读指针。运行 python software/script/test_riviera_keyboard.py 验证四键长按和分开松键。

按 1 开启双人自动油门，刹车优先。2 显示 PS/2 按键状态和错误计数，3 隐藏。0 关闭自动油门并清除按键和计数。P2 的 UDLR 对应上下左右。RX 是游戏解码错误，OS 是内核错误，均按 256 循环。若松键事件丢失，松开全部按键后按 0。
