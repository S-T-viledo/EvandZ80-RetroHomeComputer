# Sunwell：改板 HDMI 主机版体素世界

## 直接运行

PowerShell，使用仓库附带的 z88dk、现有 Python 模拟器、Pillow 和 Tk：

```powershell
$r = 'D:\evand\Documents\someSourceCode\8-bits'
$t = "$r\tmp\voxel"
$gpu = "$r\Tang-nano-20k(FPGA gpu)"
python "$r\software\script\run_voxel.py"
# 指定另一张地图（对应 Shell 命令 RUN /BIN/VOXEL.ZE 42）
python "$r\software\script\run_voxel.py" --seed 42
```

脚本单独生成 `$t\cf.img`，不写入工作中的 CF 镜像。它启动 ROM、OS、Shell，
通过串口执行 `RUN /BIN/VOXEL.ZE`。缺少旧 ROM 时，脚本从本地 Git 基线
`11c05e3` 导出冻结源码到临时目录，汇编并核对 V2 SHA-256。窗口直接发送按键，
不用回车。WASD 相对朝向移动，鼠标转头和俯仰，左键挖、右键放。M 重新初始化。鼠标不可用时恢复方向键、IJKL、F 挖、G 放。
1–7 选草地、石材、树皮、叶片、砖、晶体、砂岩，Q 退出。按键重复连续走动，
不支持组合键状态或存档。空格起跳，腾空时仍可移动和转向。试试在出生点按左键
挖掉晶体，向前走到被基座挡住，空格起跳后再按 W 登上基座，后退走下去。
Z80 用内核 100 Hz 时钟每两拍更新一次重力，碰头停止上升、脚下失去支撑会下落。

## 64×64×8 世界

出生点朝北，按四次 A 向左平移一格，再按住 W 沿砂岩路穿过拱门。也可以
沿横向道路向东或向西探索。世界两轴都首尾相接，走完 64 格会回到原处。
默认种子 2073，也可以在 RUN 命令后加 1–65535 的十进制种子。地图在启动时由
Z80 生成：32 处可重叠的阶梯丘陵、分区错开的树木、两条平路和固定出生路标。
只有最底层不可挖；返回原处仍保留编辑，退出后不存盘。

全图每格 4 位，16 KiB 加 4 KiB 行尾镜像（复制每行前 16 格以跨 X 边界），
另有 2 KiB 当前视区。代码与 BSS 共 38,402 字节，低于 46,080 字节装载上限。
GPU 仍使用原 DDA 位流和 16×16×8 局部坐标。相机超出中心区域时，Z80 将窗口
平移四格并同步调整局部坐标，逐格比较新窗口，仅对不同内容发送 VOXSET。
同步在下一次 VOX 之前完成，跳跃和碰撞仍按同一份局部地图计算。窗口移动
时可能短暂停顿，远景也会分批出现；B 键的原地转向测速不包含换区代价。

落地后按 B 先对齐翻页边界，再自动转一圈。测速结束后，画面左上角显示
`AVG xx.x FPS`，不向串口输出结果。移动或跳跃时保留上次平均值，再按 B 重新测量。
测速期间隐藏旧值，显示结果的额外一帧不计入测速。
速率按 32 次完整绘制和翻页的耗时计算，100 Hz 时钟有约一拍的量化误差。
这是连续转向吞吐量，不是键盘重复率。静止时不重复绘制。模拟器按状态读取次数
模拟命令完成，不模拟 FPGA 花费的时钟，故其 B 输出不能用作硬件帧率。

## 重建和验证

```powershell
[IO.Directory]::CreateDirectory($t) | Out-Null
$env:TMP = $t; $env:TEMP = $t
python "$r\software\script\build_host.py" "$r\software\src\app\voxel\VOXEL.C" "$r\software\bin\VOXEL.ZE"
python "$r\software\script\run_voxel.py" --test
python "$r\software\script\test_voxel_jump.py"
python "$r\software\script\test_voxel_world.py"
$iv = 'D:\evand\tools\iverilog\iverilog-v14\bin'
& "$iv\iverilog.exe" -g2012 -Wall -s tb_voxel -o "$t\tb.vvp" "$gpu\sim\tb_voxel.v" "$gpu\rtl\gfx_command_fifo.v" "$gpu\rtl\blit_engine.v" "$gpu\rtl\voxel_frame4.v" "$gpu\rtl\div32_16.v" "$gpu\rtl\raycast_col.v" "$gpu\rtl\font_rom_8x16.v" "$gpu\rtl\sdram_ctrl.v" "$gpu\rtl\sdram_framebuffer_scanout.v"
& "$iv\vvp.exe" "$t\tb.vvp" "+CMDS=$t\cmds.bin" "+FRAME=$t\frame.bin"
```

`test_voxel_world.py` 验证沿两条路各走一圈、窗口重合部分、差量写入、编辑保留
与种子复现，保存 `$t\trail.png`。`--test` 生成首帧 `$t\sunwell.png`，并保存
右转后抬头的相机参数、当前窗口地图和绘制 HUD 前的隐藏页。
仿真使用真实 FIFO、blit_engine、扫描仲裁器和 SDRAM 控制器，
仅略过开机图案写入。比对 76,800 次写入及 T_RCD 保持，未验证外部 DQ、HDMI 或 PS/2 电气行为。

### PS/2 与跳跃回归

PS/2 位中断独占备用寄存器，特别是指向 FDxx 接收环的 HL'。`-Cc-noaltreg`
不能约束预编译的 long 乘法和比较例程。中心射线先剔除超出五格的轴，再用
无符号 16 位交叉乘积比较（当前角度表穷举最大值 40500）。不要改回 long。
`test_voxel_jump.py` 通过 PA0 和 IM2 向量 44h 注入按下、松开扫描码，检查
斜视挖放、连续跳跃、空中转向和时钟回绕；它省略像素着色，不替代整帧测试。

游戏用有次数上限的轮询等待 47h 命令完成和 45h 翻页确认，不依赖跳跃时钟
作为唯一超时源。遇到 `jump clock stalled`（计时停止）、`render timeout`
（绘制未完成）或 `flip timeout`（翻页未确认）时，尝试退回文字模式报告原因。

### 320×240 流水线与测量

4 条射线各有一份 2048×3 位材质 RAM，同步广播写入。每路用整数网格 DDA
按实际穿越顺序访问体素，不再每 1/16 格采样一次。同组取最慢射线的延迟。
保留投影方向的低 6 位，比较到相邻 X/Y/Z 平面的时间差时用交叉乘积代替除法。
初始化后每越过一格只需更新差值。平行轴不参与移动，恰好穿棱或顶点时同时
推进并列的轴，着色面优先级 Z、X、Y。相机所在格必须为空。

旧版用进入体素后的采样点取纹理，近距离斜视会把直砖缝画成波浪线。现在将
交点到两个切向格面的剩余距离送入共享 UV 流水线，以比较和减法求出准确的
8×8 纹理下标。未做屏幕滤波；320×240 原生的单像素阶梯仍然存在。
共享纹理单元按光栅顺序输出，512 对像素的 FIFO 吸收扫描停顿。每两个样本
合成一个 32 位字（低地址先写左像素），在相邻两行各写一次。相对 160×120 版
采样数增加四倍，页大小、写入次数和命令格式不变。

近砖回归场景：将 `(8,7,2)` 设为砖，拍摄位置 `(8.25,6.25,3.5)`，
相机基向量字节为 `11,58,-24,63,-12,4,23,59`。`emulator.tests.test_voxel`
用独立的射线与长方体求交公式验证轮廓、面和砖纹。对单砖正面上沿的第 110–249
列拟合直线，最大偏差由约 4.99 降至 0.50 个 320×240 采样像素。

统一版采用四路 DDA。出生点参考场景逐字比对 76,800 次写入，使用配对的 spawncmd.bin 和 spawn-after.bin。不同场景的命令和帧不能混用。

## 改板硬件

使用 `z80_gpu_unified_top` 和 `tang_nano_20k_all.cst`。构建和位流路径见 [统一版指南](unified-gpu.md)。
将 `software/bin/VOXEL.ZE` 放入主机 CF 卡的 `/BIN`，从 Shell 执行 `RUN /BIN/VOXEL.ZE`。

## 通信协议

绘图和单格编辑经内核服务 42 发送，整窗同步用 Z80 汇编检查 47h 后直接写
46h（不使用备用寄存器，也不关中断）；轮询 47h 等待完成，服务 45 翻页并读 45h 确认。

* `25h len=0`：`(y<<4)|x, z, material`，z 和材质均 0–7，0 为空气。
  地址是 `z*256+y*16+x`。首次绘制前必须写完 2048 个单元；此后仅更新改动处。
* `26h len=2`：13 字节参数，X、Y 各为小端无符号 Q8.8，Z 为无符号 Q4.4，
  随后是有符号字节 `forward.xyz, right.xy, up.xyz`，单位向量按 64 缩放。
  每条相机命令共 15 字节，准星、色块和编号另走 FILL/CHAR。
* 硬件对 320×240 个采样点用焦距 256 的投影，遍历至首次命中或离开地图。
  命中后按平面世界坐标取 8×8 过程纹理、面向着色，2×2 写到隐藏页。
  Z80 沿相同中心射线按网格面次序选中 5 格内的方块。
