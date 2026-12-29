# SLAG · 熔炉封锁

## 实机

将 SLAG.ZE 和 SLAG.DAT 解压到 CF 卡的同一目录。从 Shell 进入该目录，输入 `RUN SLAG.ZE`。本版面向仓库当前的 GPU 和 PS/2 内核，使用 FF14 写指针及 FD00 位队列。加载时先解压并上传约 966 KiB 的贴图。

按 Enter 开局，N 直接换图重开，P 暂停或继续，Q 或 Esc 退出。W/S 前后走，A/D 横移，左右方向键转向，左 Shift 冲刺，空格开火，R 装填，M 开关小地图，B 切换声音。弹匣和备弹都用尽时，空格近战。

左上角小地图始终朝北，白点是玩家，青色扇形显示约 90 度视角，表示朝向和视角范围，不计算墙体遮挡。从西南角出发，拿到东南角橙色门卡，走近东北角青色出口即可撤离。七台巡逻机无需全部击毁。死亡或胜利后按 Enter 生成新地图。

## 构建和测试

在仓库根目录运行以下命令。ATLAS.C 和 SLAG.DAT 由同一脚本生成，应配套构建及部署。

```powershell
python software/src/app/slag/assets.py
python software/script/build_host.py software/src/app/slag/SLAG.C software/bin/SLAG.ZE software/src/app/slag/ATLAS.C
python software/script/run_slag.py --test --image
python software/script/check_slag_audio.py
python software/script/run_slag.py --realtime
node software/src/app/slag/host/test.cjs
```

Run-Slag.cmd 使用 --realtime 按板卡时钟调度。直接运行脚本不带参数可以加速。播放芯片声音需要 sounddevice 和音频输出设备。测试使用独立 FAT16 镜像，读取运行中游戏状态，检查 12 个布局的连通性，再经 PS/2 中断射击、控制器输入移动和撤离。截图和镜像位于 tmp/slag。

Z80 版使用 15×15 地图。每帧发射 80 条定点射线，DDA 逐格判定首个相交的墙面。相邻射线击中同一面时合并成区间，用端点的透视高度绘制三角形。墙角按投影修正，金属横纹使用固定世界高度投影，同一平面合并绘制，近墙裁剪保留透视折线。机器人有 55 档尺寸，每种补给有 41 档。位置按像素投影，遮挡按各墙段的平均深度裁剪，斜墙边缘仍可能有误差。

本版使用 SLG3 资源格式，请同时更新 ZE 和 DAT。墙体由 GPU 即时绘制，无需上传旧版分档墙面贴图。背景音乐使用系统时钟驱动 PSG。枪声由噪声与下滑锯齿波叠加，巡逻机攻击使用独立脉冲声道。音频测试会把模拟器实际寄存器输出渲染到 tmp/slag/slag-psg.wav。

浏览器版打开 host/index.html，支持鼠标、Web Audio 和 21×21 随机地图。
