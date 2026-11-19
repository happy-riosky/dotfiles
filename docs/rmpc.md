# rmpc / MPD 外部行为与排障

MPD、rmpc 和 popup 配置以 `platforms/darwin/home/` 中的对应文件为准；下载入口
及其选项由 [`manual/rmpc/README.md`](../manual/rmpc/README.md) 持有。

## 曲库中只出现部分目录

MPD 只索引可解码音频。工程文件、加密缓存和流媒体缓存即使位于音乐目录下，也不
会成为普通曲目；Apple Music 等目录还可能受到 TCC 保护。排障时先确认文件可由
MPD 解码，不要仅凭文件存在于磁盘就判断扫描失败。

macOS 上不能依赖 inotify 自动更新曲库；新增文件后的手动更新入口见
`scripts/shell/aliases.sh` 和下载器脚本。

## 歌词不显示

先检查外部 `.lrc` 是否与歌曲同名、同目录，并含可匹配的 `[ti:]` / `[ar:]` 标签；
再用 `rmpc lyricsindex` 查看实际索引结果。内嵌歌词、文件存在和歌词索引命中是
三件不同的事，不能只检查其中一项。

## brew services 只显示 error

launchd 服务列表可能不会展示 MPD 的真实 stderr。需要原始错误时前台运行：

```bash
"$(brew --prefix mpd)/bin/mpd" --no-daemon --stderr
```

修复后重启服务，并区分配置解析失败与运行时音频输出失败。

## tmux popup 中没有封面

旧式 `display-popup` 可能丢弃 sixel、passthrough 等图像转义；没有 AlbumArt 的
fallback 布局是刻意规避，而不是封面文件缺失。相关上游限制见
[tmux/tmux#4329](https://github.com/tmux/tmux/issues/4329)。实际布局选择和启动
方式以 tmux 与 rmpc 配置为准。
