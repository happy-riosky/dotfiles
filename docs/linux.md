# Linux server 平台笔记

支持范围、标准安装入口和命令见仓库 [README](../README.md)；实际包与插件分别由
`package-lists/`、`plugin-lists/` 和对应脚本决定。本文不复制这些清单。

## Multipass 磁盘耗尽

Powerlevel10k 的缓存写入报错可能只是根分区已满，而非主题配置错误。先同时检查
块空间和 inode：

```bash
df -h /
df -i /
```

需要立即恢复少量空间时可运行 `sudo apt-get clean`。若之前的包操作被磁盘耗尽
中断，释放空间后再检查 `sudo dpkg --configure -a` 和 `sudo apt-get -f install`。
不要删除 `/usr`、`/var/lib/dpkg` 或不认识的系统文件来腾空间。

## Multipass 中修改登录 shell

默认 `ubuntu` 账户的密码可能处于锁定状态，普通 `chsh` 因而无法完成 PAM 验证。
确认目标 shell 路径后，可由 sudo 直接修改当前账户：

```bash
zsh_path="$(command -v zsh)"
sudo chsh -s "$zsh_path" "$USER"
getent passwd "$USER" | cut -d: -f7
```

修改不会更换已经运行的 shell；重新登录后再检查 `$SHELL`。若主机策略禁用
`chsh`，保留现有登录 shell，不要绕过系统认证策略。

## zoxide 跳转异常

先区分命令缺失与数据库为空：

```bash
command -v zoxide
bash -lic 'type z'
zsh -lic 'type z'
```

命令存在但 `z` 未定义时，检查 shell 是否加载本仓库配置。`z` 已定义但无法跳到
目标时，多访问几次目录，或用 `zoxide add <路径>` 补录；交互筛选用 `zi`。
