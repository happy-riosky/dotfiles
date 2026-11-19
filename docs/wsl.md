# WSL 平台笔记

WSL 复用 `server` 安装入口；具体支持与检测逻辑由 `install` 和包脚本决定。

## mirrored 网络

需要让 WSL 直接使用 Windows 侧代理时，可在 Windows 用户目录的 `.wslconfig`
启用 mirrored 网络：

```ini
[wsl2]
networkingMode=mirrored
```

在 PowerShell 执行 `wsl --shutdown` 后重新进入 WSL，并用
`wslinfo --networking-mode` 验证。仅修改文件而不关闭 WSL VM 不会应用该设置。
mirrored 模式下，WSL 内的 loopback 可连接 Windows 侧监听在 loopback 的代理；
实际端口和认证仍由本机代理配置决定。

## Windows Terminal 黄金副本

Windows Terminal 会在设置界面保存时整体重写配置，而且其实时文件不在 WSL
`$HOME` 的链接域内，因此本仓库使用 manual 黄金副本而非软链接。保留与排除的
内容、应用及回写方法以 [`manual/windows-terminal/README.md`](../manual/windows-terminal/README.md)
为准。
