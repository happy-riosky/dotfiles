# Yazi

## Mermaid 预览

安装 dotfiles 后，在仓库根目录运行 `bash scripts/setup-yazi-merman`，再重启 Yazi。需要 Node.js 26、npm、curl 和 tar。脚本从 [OpenCode v2.3.2](https://github.com/anomalyco/opencode/tree/v2.3.2/packages/merman) 构建私有包 `@opencode/merman` 的终端布局代码，安装到 `${XDG_DATA_HOME:-$HOME/.local/share}/yazi/merman`。预览时使用本地 Node.js，不需要运行 OpenCode。

选中 `.mmd` 后，`Shift+←/→` 横移 12 列，`Shift+↑/↓` 小步纵向滚动，`PageUp/PageDown` 大步滚动。`Ctrl+←/→` 调整预览宽度，`T` 切换布局。纵向快捷键也适用于其他支持 `seek` 的预览器。

用 `y` 启动 Yazi 时，Mermaid 预览会和 Yazi 界面一起采用当前 tinty 色盘。切换色盘后重新用 `y` 打开即可。时序图的请求用 Base0B，响应用 Base09；没有生成色盘时，预览器使用内建的亮色或暗色配色。

支持流程图、时序图、状态图、Git 图、甘特图和时间线。仅含关系声明的 `erDiagram` 由预览层转成连接图，例如 `A ||--o{ B : owns` 的连线显示 `1 owns 0..*`，两端数字依次对应 A 和 B。ER 图不随预览栏压缩布局，窄栏中可横向滚动；暂不支持实体属性块。更换 Node.js 或迁移机器后可重新运行安装脚本。安装后可用 `node --test tests/yazi-merman.mjs` 检查渲染。
