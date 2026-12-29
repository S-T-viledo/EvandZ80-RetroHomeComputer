# hostlib —— 宿主机快速编译用的 lib80 兼容库

`hostlib` 只用于**在 PC 上快速交叉编译**并在模拟器里调试，不拷进 CF 镜像。
它对外接口与 `../lib80` 相同（`STRING.H`、`MEMORY.H`、`STDIO.H`、`FS.H`、
`STDLIB.H`、`GPU.H`、`FLOAT.H`），但底层实现走 z88dk/sccz80：

```
app.c ── zcc/sccz80 ── z80asm ── pack(Z8AP) ── APP.ZE ── 模拟器运行
```

## 用法

```powershell
python software/script/build_host.py <源文件.C> <输出.ZE> [更多.C]
# 例：
python software/script/build_host.py software/src/app/hello/HELLO.C software/bin/HHELLO.ZE
python software/script/build_host.py software/src/app/demo/DEMO.C  software/bin/HDEMO.ZE
python software/script/make_cf.py
python software/script/run_emulator.py
```

`build_host.py` 会自动：
- 把源码里的 `/LIB80/INCLUDE/...`、`/LIB80/SRC/...` 绝对路径改写到 `hostlib`；
- 用 `zcc +z80 -clib=classic -compiler=sccz80` 编译；
- 链接 `math48` 供浮点使用；
- 从 zcc map 读取 `__DATA_END_tail`/`__BSS_END_tail`，去掉 BSS 填充后打包成 Z8AP。

## 结构

```
hostlib/
  include/  与 lib80 相同的公开头文件
  src/      lib80 C 实现的宿主副本 + HOSTGLUE.C/HOSTGPU.C
  asm/      crt0.asm（主机启动）、GATE.ASM（fastcall syscall/port 门）
```

## 与目标机 lib80 的差异

- 编译器/ABI：sccz80 标准调用约定，不是 C80；应用源码通常无需改动。
- 浮点：使用 z88dk `math48`（sccz80 double 为 48 位），与 C80 的 binary32
  数值细节可能略有差异；`print_float` 输出格式一致。
- GPU：init/shutdown/present/command 使用同样的内核服务与端口；
  `gpu_stream`（staging 上传）在宿主机版暂未实现，返回 112。
- `hostlib` 目录不会被 `make_cf.py` 打包，因此不会出现在 CF 镜像里。
