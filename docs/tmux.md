# tmux-fingers 中文换行

tmux-fingers 2.7.1 用 UTF-8 字节数估算行宽，会给写满一行的中文多补空格，
导致 hint 界面额外换行。仓库维护一份显示列宽补丁，保留跨软换行的匹配和原样复制。

已有上游插件 checkout 时，安装 Crystal 1.19 或兼容版本、Shards 和构建依赖，然后在仓库根目录运行：

```sh
scripts/tmux-fingers-fix
python3 tests/tmux-fingers.py ~/.tmux/plugins/tmux-fingers/bin/tmux-fingers
```

脚本在临时目录构建，成功后只替换插件的 `bin/tmux-fingers`，不改源码 checkout。
现有 tmux 服务若还未加载插件，可执行 `tmux source-file ~/.tmux.conf`。
如果 `tmux show -gv @fingers-cli` 指向其他位置，上游启动脚本优先选了 PATH 里的版本；
需要先让它使用插件目录下的二进制。插件升级后若仍需要补丁，重新运行脚本；
补丁不兼容时会报错，原二进制不变。

### 跨行 URL 和路径

自动折行仍按一个目标识别。程序主动换行时，`prefix+f`（URL 也可用 `prefix+u`）会把
以 `/` 或 URL 查询分隔符 `&` 结尾的目标与下一行的相对片段合并。下一行须缩进，或看起来像路径、
文件名或 URL 查询参数。如果断在目录名或文件名中间，上一行铺满 pane 或下一行有缩进时，
也会合并看起来像路径或文件名的续行。提示键只出现在首行，复制时去掉续行的换行和缩进。
绝对文件路径在没有明显续行线索时，只有拼接后确实是本地文件才会合并；即使续行以 `/`
开头也适用，但续行本身若是已存在的绝对路径则保留为独立目标。以协议开头的另一个 URL、
以及以 `./`、`../`、`~/` 开头的路径不会被吞并。

## PNG 预览

`Prefix f` 后直接按 PNG 的 hint，会在居中的 tmux 浮动 pane（宽高各 45%）用 `chafa` 渲染，按 Enter 关闭。
Kitty 和 Ghostty 使用 Kitty 像素协议，其他终端由 Chafa 自动选择；不支持浮动 pane 的旧版 tmux 回退到新窗口。
`Ctrl+hint` 只复制原路径，不打开窗口或菜单。带空格的路径可用反引号包住，让 tmux-fingers 匹配整条路径。
如果窗口提示找不到 `chafa`，请安装它（macOS：`brew install chafa`）。
