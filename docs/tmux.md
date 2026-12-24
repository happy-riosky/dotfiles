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
