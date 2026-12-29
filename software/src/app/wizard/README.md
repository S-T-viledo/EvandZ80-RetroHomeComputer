# The Wizard of the Ages · Z80

将 WIZARD.ZE 和 WIZARD.DAT 放进 CF 卡同一目录，进入目录执行 RUN WIZARD.ZE。仓库内可双击 Run-Wizard.cmd，使用 Python 和本项目模拟器运行。

标题和关卡介绍各按一次 Enter 或空格。左右方向键或 A、D 移动，上方向键或 W 跳跃，空中可再跳一次。空格发射，按住蓄力，松开或蓄满释放。下方向键或 S 切换已解锁的法术。P 暂停，B 静音，Q 或 Esc 退出。

每个时代收集三枚符文，前往右侧挑战首领。后续时代可用雷电或火球打破可破坏的障碍。

## 移植与验证

从用户提供的 6502 源码重新汇编并比对原始 PRG，提取标题、地图、图块和精灵。Z80 端重写运动、碰撞、敌人、首领和界面。音轨取原曲开头最多 128 行改编为三声部 PSG 循环，音色、时序和战斗行为与 C64 有差异。

在仓库根目录使用项目的 z88dk 工具链和 Python 环境执行以下命令。生成资源需要保留 software/src/app/wizard/c64 中的原始文件。

    python software/src/app/wizard/assets.py
    python software/script/build_host.py software/src/app/wizard/WIZARD.C software/bin/WIZARD.ZE software/src/app/wizard/LEVELS.C
    python software/script/run_wizard.py --test --image

测试会生成 tmp/wiztest/wizard.img 和截图。测试通过写入角色位置与弹丸状态检查符文拾取、首领战和关卡切换，仍需手动验证完整路线与实机表现。
