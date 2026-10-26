# docs 索引

## 平台指南

| 文档 | 内容 |
|---|---|
| [linux.md](linux.md) | Debian/Ubuntu `server` profile 从零安装与验收（含 Multipass） |
| [macos.md](macos.md) | `full` profile 应用配置：Preferences 恢复/导出、Amethyst、AeroSpace、Hammerspoon、Homerow、Mouseless、tinty、Docker、TCC |
| [termux.md](termux.md) | Termux 从零安装、zsh-vi-mode 补丁与已知问题 |
| [wsl.md](wsl.md) | WSL2（复用 `server`）安装实录：网络、骨架文件冲突、版本敏感工具、Windows Terminal 黄金副本 |

## 应用专题

| 文档 | 内容 |
|---|---|
| [theming.md](theming.md) | tinty 主题总纲：受管/运行时布局、各应用接线、排障 |
| [aerospace.md](aerospace.md) | AeroSpace 使用指南：基础键位、本仓库自定义配置、跨显示器工作流 |
| [opencode.md](opencode.md) | OpenCode/ECC 配置目录、加载优先级、模型覆写（ocor） |
| [gh.md](gh.md) | gh CLI 与 gh-dash 扩展：安装、认证、常用命令、gd 启动器、sub-issues 面板、主题跟随 |
| [neovim.md](neovim.md) | Neovim（Kickstart + vim.pack）受管文件、主题、插件、维护 |
| [nvim-markdown.md](nvim-markdown.md) | Neovim markdown：render-markdown + aerial 阅读环境、callout 块编辑 |
| [obsidian.md](obsidian.md) | Obsidian 官方 CLI/URI 手册；`obs` 包装命令见 manual/obsidian/ |
| [rmpc.md](rmpc.md) | rmpc/MPD 音乐播放：受管配置、新增下载工作流（.lrc 补 tags + mpu）、歌词排障 |
| [键盘键位](../manual/keyboards/vial/README.md) | 键盘键位体系：vial（三块 Vial 键盘，keymap.toml 单一事实源）+ [karabiner-miryoku（内置键盘移植）](../manual/keyboards/karabiner-miryoku/README.md)，位于 `manual/keyboards/` |

## 参考

| 文档 | 内容 |
|---|---|
| [tinty-themes.md](tinty-themes.md) | 特殊 base16 主题速查（纯黑/灰度/纯白/复古），含复现命令 |
| [todo.md](todo.md) | 活跃待办与备忘 |
| [progress.md](progress.md) | 操作记录（开发日志），归档规则见文内 |

## 归档

只读历史，不再更新：

- [archive/MIGRATION_PLAN.md](archive/MIGRATION_PLAN.md)：重构迁移计划
- [archive/progress.md](archive/progress.md)：重构收尾记录（含 A–E 待办清单）
- [archive/operations.md](archive/operations.md)：已完成的操作记录

## 第三方

- [third-party/kickstart-MIT.md](third-party/kickstart-MIT.md)：kickstart.nvim 的
  MIT 许可证原文（法律文本，保留英文）
- [third-party/tmux-power-MIT.md](third-party/tmux-power-MIT.md)：wfxr/tmux-power
  的 MIT 许可证原文（vendored 状态栏引擎，见 [theming.md](theming.md)）
