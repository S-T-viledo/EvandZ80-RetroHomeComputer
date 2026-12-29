# 星轨飞驰 / PRISM RUN

在仓库根目录运行以下命令。试玩脚本从私有 FAT16 镜像启动 Z80 Shell，不会改写工程里的 CF 或 SD 镜像。

```powershell
python software/script/run_prism.py
python software/script/run_prism.py --realtime
python software/script/run_prism.py --test --image
```

默认模式按 30 Hz 调度，每次换页前允许模拟器多执行一些周期。原速模式按 7.3728 MHz 调度。测试模式通过串口输入跑完整条赛道，输出截图和可选的独立镜像到 tmp/prism。将 software/bin 下的 PRISM.ZE 和 PRISM.DAT 一起复制到 CF 的同一目录。根目录下执行 `RUN PRISM.ZE`，放在 /GAMES 下则执行 `RUN /GAMES/PRISM.ZE`。加载阶段会显示进度条。

空格出发、跳跃或重玩。左右键或 A/D 每次移动一条车道。上/W 切到高速，下/S 切到低速，X 恢复巡航。青色箭头会暂时加速，红底双白线会暂时减速到 40 km/h。两种速度带都可以通过换道或跳跃避开。P 暂停，R 重开，Q 或 Esc 退出。碰撞或坠落增加两秒，在最近的 360 米分段起点重生。计时使用游戏步数，每 30 步为一秒。

## 最高分

每颗钻石计一分，通关后显示 SCORE 和 BEST。成绩刷新时，游戏在 CF 根目录轮换写入 PRISM0.HI 和 PRISM1.HI。模拟器试玩脚本正常退出时将有效最高分保存到 tmp/prism/best.hi，下次启动自动载入。测试使用隔离存档，不会修改玩家记录。

本版资源使用 PRM2 格式，更新时请一起替换 PRISM.ZE 和 PRISM.DAT。

## 构建

```powershell
python software/src/app/prism/assets.py
python software/script/build_host.py software/src/app/prism/PRISM.C software/bin/PRISM.ZE software/src/app/prism/TRACK.C
```

资源生成需要 Pillow 和 NumPy。assets.py 读取 host/track.js 和 host/galaxy.png，生成 TRACK.C 和 PRISM.DAT。修改赛道或图像后应同时更新两份产物并重新编译。主机版可直接打开 host/index.html。

Z80 版使用固定视点。GPU 将预投影的三条车道按深度切片，绘制透明贴图。Z80 按距离查表得到屏幕坐标、物体尺寸和跳跃高度。彩球有 16 个滚动相位。晶体分布和烟花已按硬件绘制预算简化。

## CF 启动排查

旧版固定从 /BIN 打开资源，失败时 Shell 显示 RUN error 01。新版只读取程序同目录的配套资源。Shell 1.x 没有传递程序路径的系统调用，GAMEDAT.H 会只读识别 Shell 驻留的 RUN 命令和参数指针。若使用其他启动器或不同布局的 Shell，请先 CD 到游戏目录再运行。目录测试可执行 `python software/script/test_game_cf.py`。
