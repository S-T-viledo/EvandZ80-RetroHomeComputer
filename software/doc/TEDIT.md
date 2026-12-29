# TEDIT 中英文编辑器

在仓库根目录运行 `python -m emulator --gui`，进入 Shell 后执行 `RUN /BIN/TEDIT.ZE`。可附带一个 CF 短路径，例如 `RUN /BIN/TEDIT.ZE /NOTES.TXT`。模拟器默认用内存中的 CF，关闭窗口前请留意文件不会自动写回主机。

## 操作

| 按键 | 功能 |
| --- | --- |
| Alt 或 Esc | 打开或收起菜单。正在输入拼音时先取消拼音 |
| 左右、上下、Enter | 切换菜单、选择项目、执行 |
| F2、F3、F4、F5 | 保存、打开、新建、另存为。路径采用 CF FAT16 8.3 格式 |
| 轻按 Shift | 切换 EN 和 CN。中文模式下每次输入一个拼音音节，空格选首字，1 至 9 选候选，左右键翻候选页 |
| Home、End、PgUp、PgDn | 行首、行尾、向上或向下翻页 |
| Backspace、Delete | 删除前一个或后一个字符，也可删除选区 |
| File → Exit | 返回 Shell。有未保存内容时按 Y 放弃，其他键取消 |

将光标移到要选择的第一个字符前，按 Alt → Option → Select text → Enter。此时光标位置成为选区起点，尚未选中任何字符。用方向键向前或向后连续选择，反向移动可缩小选区。选择 Option → Cancel selection 可取消。Select all (part) 会选中整个加载段。

Copy 或 Cut 后移动光标，用 Paste 粘贴。输入可替换选区。剪贴板最多 1024 字节，换文件后仍可用，退出即清空。

Preference 中选中一项，按 Enter 循环换色，Defaults 恢复默认值。上下栏共用配色，正文单独设置。设置只在本次运行生效。

底栏显示行号、屏幕列号、修改标记 `*`、文件名及分段状态。汉字占两列，Tab 占四列。使用 ASCII 和 GB2312，支持 LF、CRLF，未提供 UTF-8 转码。新文件默认 CRLF。

## 分段与保存

程序以双缓冲显示 24 行正文。长行水平滚动。每段通常读入 4096 字节，尽量在换行处断开，最多编辑至 5120 字节。到段首或段尾继续移动可切换分段。跨段前需保存修改，选区限当前段。段索引最多 192 项，实际可导航大小取决于换行位置。行列计数为 16 位。

向前读保留预读数据。向后跳需从文件开头跳过前缀，文件越大等待越久。保存时按扇区复制未编辑的前缀和后缀。覆盖时需有足够空间暂存完整文件。程序先在同目录写入 `TEDIT.$$`，再把原文件改名为 `TEDIT.BAK`，最后将临时文件改为目标名并清理备份。遇到同名文件会停止覆盖。写入中断后应先核对这两个文件和原文件再决定恢复方式。

## 构建与验证

在仓库根目录执行以下命令。构建复用 EDITCJK 生成的词表和拼音查询代码。测试使用独立 CF 镜像，截图写入 `tmp/tedit/`。测试镜像在下次运行测试时会重建。

```powershell
python software/script/build_tedit.py
python software/script/test_tedit.py
python -m emulator --gui --cf tmp/tedit/cf.img
```

测试镜像中可执行 `RUN /BIN/TEDIT.ZE NOTES.TXT` 查看混排示例。
