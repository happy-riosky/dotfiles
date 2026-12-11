# opencode-cli

`cli.json` 的黄金副本。OpenCode 拥有运行时文件
`~/.config/opencode/cli.json`，这里只保存要版本化的内容。客户端配置统一使用 V2
的 `cli.json`，V1 的 `tui.json` 已移除，不再保留迁移源。

## 为什么不软链

OpenCode 写 CLI 设置用 temp + rename 原子落盘（文件权限 `0600`），rename 不跟随
软链，第一次 `/settings`、切主题或改键位就会把叶子软链顶回实体文件。所以
`home/.config/opencode/` 下的其他文件走 Stow，`cli.json` 走复制。

## 文件

| 文件 | 角色 |
| --- | --- |
| `cli.json` | 黄金副本，手工同步并提交 |

## 用法

改动后把 live 文件收回仓库：

```bash
cp ~/.config/opencode/cli.json ~/dotfiles/manual/opencode-cli/cli.json
```

新机器或文件丢失时恢复：

```bash
cp ~/dotfiles/manual/opencode-cli/cli.json ~/.config/opencode/cli.json
```

## 注意

- 主题依赖 `theme.name = "tinty-current"` 和 `plugins` 里的 tinty 插件路径，
  恢复副本会一并带回；改这两项后记得同步。
- 不要删掉 live 文件后等 OpenCode 自动重建：没有 `tui.json` 迁移源时，它会用
  默认值或残留的 `kv.json` 新建，主题和插件都会丢。
