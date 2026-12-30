# Yazi

## Mermaid 预览

安装 dotfiles 后，在仓库根目录运行 `bash scripts/setup-yazi-merman`，再重启 Yazi。需要 Node.js 26、npm、curl 和 tar。脚本从 [OpenCode v2.3.2](https://github.com/anomalyco/opencode/tree/v2.3.2/packages/merman) 构建私有包 `@opencode/merman` 的终端布局代码，安装到 `${XDG_DATA_HOME:-$HOME/.local/share}/yazi/merman`。预览时使用本地 Node.js，不需要运行 OpenCode。

选中 `.mmd` 后，`Shift+←/→` 横移 12 列，`Shift+↑/↓` 小步纵向滚动，`PageUp/PageDown` 大步滚动。`Ctrl+←/→` 调整预览宽度，`T` 切换布局。纵向快捷键也适用于其他支持 `seek` 的预览器。

用 `y` 启动 Yazi 时，Mermaid 预览会和 Yazi 界面一起采用当前 tinty 色盘。切换色盘后重新用 `y` 打开即可。时序图的请求用 Base0B，响应用 Base09；没有生成色盘时，预览器使用内建的亮色或暗色配色。

支持流程图、时序图、状态图、Git 图、甘特图和时间线。仅含关系声明的 `erDiagram` 由预览层转成连接图，例如 `A ||--o{ B : owns` 的连线显示 `1 owns 0..*`，两端数字依次对应 A 和 B。ER 图不随预览栏压缩布局，窄栏中可横向滚动；暂不支持实体属性块。更换 Node.js 或迁移机器后可重新运行安装脚本。安装后可用 `node --test tests/yazi-merman.mjs` 检查渲染。

## Mermaid 大图

选中 `.mmd` 后按 `O`，选择 **Mermaid Preview (Local)**。`Enter` 仍按原方式打开源码；侧栏仍使用字符预览。浏览器使用本机 Mermaid 在页面中直接渲染源码，保留原生 ER 标记，不预先生成静态 SVG 文件。本地和线上浏览器预览都采用 Mermaid 默认配色，不注入 tinty 色盘；图中显式指定的样式不受影响。

用 **Fit** 适配窗口并居中，滚轮或 **+** / **−** 缩放，按住鼠标左键拖动图表，即使整张图已经适配窗口也可以移动。**Download PNG** 保存整张图，**Copy image** 把整张图复制到剪贴板；复制不可用时可改用下载。打开后不需要回 Yazi 确认。本地页面和源码暂存在 `${XDG_CACHE_HOME:-$HOME/.cache}/yazi/mermaid-preview/`，下次打开本地预览时清理超过一天的条目。

本地查看器需要 Python 3、浏览器和本机 Mermaid 浏览器包；打开预览时不联网，也不需要启动服务。之前装在同一目录的 Mermaid CLI 已包含该浏览器包；新安装只需要用 npm 安装 Mermaid：

```sh
npm install --prefix "${XDG_DATA_HOME:-$HOME/.local/share}/yazi/mermaid-image" \
  --ignore-scripts --no-audit --no-fund mermaid@12.4.1
```

### 线上预览

也可以按 `O` → **Mermaid Live (Online)** 在默认浏览器里打开 Mermaid Live。这个入口不依赖本机 Mermaid，也不会在本地预览失败时自动触发。

图表源码编码在链接的 `#` 片段中。片段不随初始 HTTP 请求发送，但网页可以读取它，浏览器历史或分享的链接也可能保留它。不要用这个入口打开含敏感内容的图表。
