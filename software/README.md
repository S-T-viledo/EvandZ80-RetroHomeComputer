# software —— Z80 自给自足开发树（可选主机加速）

目标机（Z80）可以直接从 CF 卡自举开发：源码、编译器、链接器、lib80 用户库、
构建脚本和文档都在本目录。现代 PC 是可选项，用于：
- 生成 CF 镜像、启动模拟器调试；
- 用 `hostlib` 在宿主机上快速交叉编译（只用于迭代，不进入 CF 镜像）。

## 目录

```
software/
  bin/          OS.BIN、SHELL.BIN 和所有 .ZE 工具/应用（进 CF）
  src/
    common/     稳定 ABI / 硬件 / 错误码 / 格式头文件与共享汇编（中性契约）
    kernel/     内核与 SHELL 源码（不 include 任何 app 代码）
    app/
      compiler/ ASM、LINK、C80X、C80 的源码与链接清单（可构建）
      basic/    BASIC 解释器（BASIC.ASM、FLOAT.ASM、BASIC.LST）
      hello/    lib80 控制台示例
      demo/     lib80 GPU + 浮点示例
      template/ 新程序模板
      legacy/   旧程序归档（仅供主机参考，不进 CF，文件名可超过 8.3）
  lib80/        目标机用户 C 库（C80 方言）
    include/    Z8.H STRING.H MEMORY.H STDIO.H FS.H STDLIB.H GPU.H FLOAT.H
    src/        STRING/MEMORY/STDIO/FS/STDLIB/GPU/FLOAT 的 C 实现
    asm/        START.ASM SYSCALL.ASM GPU.ASM FLOAT.ASM
  hostlib/      宿主机快速编译兼容库（z88dk/sccz80，不进 CF）
    include/ src/ asm/ README.md
  doc/          目标机可读的 ASCII 说明（进 CF）
  sh/           Z80 Shell 构建/运行脚本（进 CF）
  script/       主机端 Python 工具（不进 CF）
  cf_image.img  由 script/make_cf.py 生成的镜像
```

## 关键约定

- **解耦**：`src/kernel` 与 `src/app` 不互相 include；二者只共享 `src/common`
  的中性契约头和 `lib80`。
- **路径**：内核的文件打开解析器不支持 `..`，所以跨目录 INCLUDE 一律用 CF 绝对
  路径（如 `/SRC/COMMON/ABI.INC`）；只有同目录才用短名。
- **8.3**：进 CF 的路径必须 8.3（8 字符主名 + 3 字符扩展名）。`make_cf.py`
  会校验并拒绝超长路径。
- **不进镜像**：`legacy/`、`script/`、`hostlib/`。
- **启动**：冻结 ROM 从 CF 根加载 `OS.BIN`，内核从 CF 根加载 `SHELL.BIN`，
  因此镜像根目录仍有这两个文件（`bin/` 内保留规范副本）。

## 主机工具（script/）

```powershell
python software/script/make_cf.py                 # 生成 software/cf_image.img
python software/script/run_emulator.py            # 启动并打印串口输出
python software/script/run_emulator.py "VER" "LSDIR"
python software/script/migrate_from_z80os.py      # 从旧 z80-os 重组源码（一次性/可重复）
```

## 宿主机快速编译（hostlib）

目标机自举编译较慢时，可用 `hostlib` 在 PC 上快速交叉编译。接口与 lib80 相同，
但**不会**拷进 CF 镜像：

```powershell
python software/script/build_host.py software/src/app/hello/HELLO.C software/bin/HHELLO.ZE
python software/script/build_host.py software/src/app/demo/DEMO.C  software/bin/HDEMO.ZE
python software/script/make_cf.py
python software/script/run_emulator.py
```

`hostlib` 使用 z88dk/sccz80 + math48，产物是可直接在模拟器运行的 Z8AP；适合
日常迭代。最终仍应定期用目标机 `SH/MK*.SH` 自举链验证。详见
[hostlib/README.md](hostlib/README.md)。

## 目标机（Shell 中）

```text
RUN /SH/MKASM.SH      重建 ASM     到 /BIN
RUN /SH/MKLINK.SH     重建 LINK
RUN /SH/MKC80X.SH     重建 C80X
RUN /SH/MKC80.SH      重建 C80
RUN /SH/MKOS.SH       生成 /SRC/KERNEL/OS.NEW
RUN /SH/MKSHELL.SH    生成 /SRC/KERNEL/SHELL.NEW
RUN /SH/MKLIB1.SH     构建 lib80 核心对象（START/SYSCALL/STRING/MEMORY）
RUN /SH/MKLIB2.SH     构建 lib80 核心对象（STDIO/FS/STDLIB）
RUN /SH/MKLIB3.SH     构建 GPU 对象（GPUDRV/GPU）
RUN /SH/MKHELLO.SH    编译/链接 hello
RUN /SH/RUNHELLO.SH   运行 hello
RUN /SH/MKDEMO.SH     编译/链接 GPU+浮点 demo
RUN /SH/RUNDEMO.SH    运行 demo
RUN /SH/MKBASIC.SH    构建 BASIC
RUN /SH/RUNBASIC.SH   运行 BASIC
```

## lib80 设计

lib80 从内核 RST 08h 服务与 C80 语言规范重新设计，不兼容旧库写法：

- 一个汇编桥 `int l80_syscall(service, a, b, c)`：a→HL、b→DE、c→BC、service→A。
- C 层按模块提供：`STRING.H`、`MEMORY.H`、`STDIO.H`、`FS.H`、`STDLIB.H`，
  以及按需包含的 `GPU.H`（Tang Nano GPU2 2D：清屏/FILL/RECT/LINE/字符/文本/
  BLIT/翻页）和 `FLOAT.H`（fabs/fsqrt/print_float）。
- 内存为 1024 字节 bump 分配器；文件为单读/单写句柄的顺序接口。
- GPU 驱动在 `lib80/asm/GPU.ASM`，C 层参数打包在 `lib80/src/GPU.C`。
- 浮点：C80 会按编译单元自动注入运行时，因此 `FLOAT.C` 采用源码 include
  （`#include "/LIB80/SRC/FLOAT.C"`），镜像在 `/SRC/C80/LIB/FLOAT.ASM` 提供运行时。
- 汇编里 C80 改写的十六进制符号只集中在各 `asm` 文件末尾的 “C80 ABI export
  table”，主体代码使用可读名字。
- 详见 `doc/PROGRAM.TXT`。

## C80 方言要点

- 无字符串字面量：用数值 ASCII 数组；
- 无 `void` 返回类型：统一 `int`，返回 0；
- 不支持裸函数调用语句：必须 `status = f(...);`；
- 无 `++/--`、复合赋值、三目、逗号表达式、`do/while`；
- 每个编译单元函数表上限 32：只 include 用到的 lib80 头，不要一次性全 include；
- `int`/指针 16 位，`char` 无符号 8 位。

## 已验证

- 目标机自举：ASM 汇编整份 C80 源码，原生输出与主机构建 payload 逐字节一致
  （20551 字节）。
- 目标机工具链：`MKASM`、`MKLINK`、`MKC80X`、`MKC80`、`MKOS`、`MKSHELL`
  均成功。
- lib80 核心对象（START/SYSCALL/STRING/MEMORY/STDIO/FS/STDLIB）由板载 C80→ASM
  构建；hello 输出 `Hello from lib80!` 与 `42`。
- GPU2：`MKLIB3` 生成 `GPUDRV.OBJ`/`GPU.OBJ`，`MKDEMO` 链接运行；帧缓冲验证
  `(50,50)=31`（青色填充）、矩形内部为 0，CLEAR/FILL/RECT/LINE/CHAR/TEXT/
  PAGE_FLIP 全链路生效。
- 浮点：demo 输出 `fsqrt(2)=1.4142`、`1.5+2.25=3.75`。
- hostlib：主机编译的 hello 与 GPU+浮点 demo 均在模拟器运行通过，输出与像素
  与目标机构建一致（浮点为 sccz80 math48，数值细节可能略有差异）。

## Z80 端的图形、合成器与输入

在仓库根目录运行 `python software/script/run_basic.py --demo`，进入 READY 后输入
`RUN`。省略 `--demo` 即可进入空白工作区。启动器使用独立 CF，启动时从
`basic-projects` 导入根目录的 BAS 文件，窗口关闭时导出新建的 BAS 文件。
文件主名请使用 1 到 8 个英文字母、数字、下划线或减号，AVDEMO.BAS 留给示例。
用 `SAVE /TEST.BAS` 保存，已有文件请换名。可用 `--projects` 指定其他目录。

完整开发 CF 上运行 `RUN /BIN/BASIC.ZE`，然后输入
`LOAD /SRC/APP/BASIC/AVDEMO.BAS` 和 `RUN`。
详见 [BASIC 命令手册](doc/BASIC.TXT)。
Tiny BASIC 3.0 支持有符号 32 位整数、单精度浮点、一维和二维数组。
表达式先乘除后加减，整数相除向零取整，浮点除法可写成 `7/2.0`。
程序与数组动态共享约 34 KiB，输入 `PRINT FRE` 查看可用字节数。
行号范围 0 到 65535，每行语句最多 120 个字符。每次 RUN 清空变量和数组。
在独立启动器输入 `LOAD /BIN/ARRAY.BAS` 和 `RUN` 查看[二维数组示例](src/app/basic/ARRAY.BAS)。
完整开发 CF 中的示例位于 `/SRC/APP/BASIC/ARRAY.BAS`。
原 2.0 实验源码保存在 `src/app/legacy/BASIC/DRAFT2.ASM`。
用 `python software/script/build_basic.py` 更新 BIN 下的程序，或在目标系统运行
`RUN /SH/MKBASIC.SH` 后执行 `RUN /SH/RUNBASIC.SH` 测试自举版本。

在开发 CF 的 Shell 中依次执行以下命令构建 lib80 视听示例。

```text
RUN /SH/MKLIB1.SH
RUN /SH/MKLIB3.SH
RUN /SH/MKLIB4.SH
RUN /SH/MKAV.SH
RUN /LIB80/OBJ/AVTEST.ZE
```

- DEVICE.OBJ 提供 PSG.H、MOUSE.H、TIME.H。PSG 的第二个音量参数为衰减值，0 最响、15 静音。BASIC 的音量方向相反。鼠标状态由只读宏取得。
- GFXPLUS.OBJ 依赖 GPUDRV.OBJ，补充 GPU.H 的精灵、裁剪、滚动、光标、三角形和纹理接口，以及 MESH.H 的网格操作。Z8.H 同步系统调用编号。
- C80 每个编译单元限 32 个函数和 64 个宏。按需引用头文件，可参考 [AVTEST.C](src/app/demo/AVTEST.C) 和 [DEVTEST.C](src/app/demo/DEVTEST.C) 分开编译。单次调用最多传 8 个参数，mesh_draw 最后一个参数为 `flags + 256*tint`。
- 在仓库根目录运行 `python software/script/test_basdev.py` 和 `python software/script/test_native80.py`，两项测试均使用临时 CF。
