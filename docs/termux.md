# Termux 平台笔记

标准安装与验收入口见仓库 [README](../README.md)。包、链接和插件内容以相应清单及
脚本为准。

## Termux:API 必须来源匹配

Android 端的 Termux:API 应用与 Termux 本体应来自同一发行来源。`termux-api`
包只提供命令行客户端，不能替代 Android 应用；来源不匹配时，电池状态等 API
命令可能不可用。

## zsh-vi-mode 光标样式

Termux 的 Zsh 可能无法编译上游恢复光标样式所用的正则，典型错误为：

```text
zvm_cursor_style:34: failed to compile regex: trailing backslash (\)
```

仅关闭光标样式开关仍可能触发恢复路径。使用仓库的显式补丁，而不是手工修改
插件检出：

```bash
./scripts/termux-zvm-fix --dry-run
./scripts/termux-zvm-fix
```

补丁内容以 `scripts/termux-zvm-fix` 为准。代价是光标形状不再随编辑模式变化；
验证时除移动和插入命令外，还应确认启动及执行命令后均无正则错误。
