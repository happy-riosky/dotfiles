# macOS 应用配置笔记

标准链接、包安装和插件入口见仓库 [README](../README.md)。具体应用配置与键位以
`platforms/darwin/home/` 中的文件为准。

## Preferences 与快捷键黄金文件

macOS Preferences 和系统快捷键使用 `platforms/darwin/managed/` 中的真实文件，
不使用软链接；恢复与导出逻辑由 `scripts/{prefs,hotkeys}-{restore,export}.sh`
持有。这样避免应用或系统偏好服务重写文件时破坏仓库链接。

TCC 保护域可能拒绝普通复制并报告 `Operation not permitted`。此时应给终端授予
完全磁盘访问或手动复制，不要强行绕过系统保护。

## Hammerspoon Space 操作

`hs.spaces` 依赖辅助功能行为和非公开 API，操作可能短暂显示 Mission Control。
删除 Space 的工作流不应顺带关闭窗口；全屏、Split View 和分配给所有桌面的
窗口需要单独处理。实际绑定和守卫见 `platforms/darwin/home/.hammerspoon/init.lua`，
运行时行为见 [`hs.spaces` 文档](https://www.hammerspoon.org/docs/hs.spaces.html)。

## Mouseless 外部编辑

Mouseless 在启动时读取 YAML，外部修改不能依赖热重载。编辑前应从应用菜单优雅
退出并确认进程已停止，再修改并重新启动；否则运行中的实例或设置界面可能保留、
写回旧配置。菜单内配置编辑器则是保存后持久化。配置位置以受管 YAML 为准，绑定
语义见 [Mouseless 官方文档](https://mouseless.click/docs/customizing_mouseless.html)。

## Amethyst 与 AeroSpace

Amethyst 的自定义 YAML 与 GUI 偏好不要同时维护同一设置；其优先级和配置语法见
[官方配置文档](https://github.com/ianyh/Amethyst/blob/development/docs/configuration-files.md)。
AeroSpace 的运行时注意事项另见 [aerospace.md](aerospace.md)。

## Docker Desktop

Docker Desktop 的 daemon 配置保持为本机真实文件，不纳入受管链接，因为应用启动
时可能拒绝软链接。设置入口见
[Docker 官方说明](https://docs.docker.com/desktop/settings-and-maintenance/settings/#docker-engine)。

## tinty

主题配置和运行时产物的边界见 [theming.md](theming.md)。
