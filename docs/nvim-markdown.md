# Neovim Markdown 手册（阅读环境 + callout 编辑）

由两个插件与一个纯 Lua 模块组成，均通过 `home/.config/nvim/lua/custom/plugins/`
下的模块加载：

- **render-markdown.nvim** — buffer 内渲染 markdown（正文阅读视图）
- **aerial.nvim** — 大纲侧栏（frogmouth 的 Contents 面板）
- **markdown.lua** — 纯 Lua 零依赖：选区 ↔ callout 块变换（写作工具）

前置依赖（kickstart 配置已具备）：markdown / markdown_inline treesitter parser、
mini.icons、Nerd Font、termguicolors。markdown 大纲走 treesitter backend，无需 LSP。

## 开场三步

```bash
nvim ~/dotfiles/README.md   # 打开即渲染
<leader>a                   # 开 TOC 侧栏并聚焦
q                           # 关侧栏回到正文
```

## 一、正文渲染 — render-markdown.nvim

| 操作 | 效果 |
|---|---|
| （无操作） | normal 模式自动渲染：标题底色、表格对齐、真实 checkbox、代码块边框 |
| 光标移动 | anti-conceal：光标行自动还原原文 |
| `i` → `Esc` | 编辑时原文、退出后恢复渲染 |
| `<leader>tm` | 全局开关渲染 |
| `:RenderMarkdown preview` | 侧边常渲染视图（不受模式影响） |
| `:RenderMarkdown expand` / `contract` | 增/减光标周围原文显示范围 |
| `:RenderMarkdown config` | 查看与默认配置的差异（调优起点） |

Checkbox 状态渲染：obsidian.nvim 的 `<cr>` / `<leader>ch` 默认循环
` ` → `~` → `!` → `>` → `x`（`- [-]` 手输）；`~`/`!`/`>`/`-` 以 ASCII 字符
渲染着色（蓝/红/橙/暗），配置见 `custom/plugins/render-markdown.lua` 的
`checkbox.custom`。

模板块：`custom_handlers.html` 通配渲染成对标签（含单字，如 `<template>`、
`<questionnaire-template>`）——隐藏开/闭标签，块首行显示蓝色 `󰈙 <tag名>`、
末行显示蓝色 `/<tag名>`（底色与所在块一致），并像代码块一样按行铺满 `gui01`
底色；嵌套块用 `gui02` 深一档区分。代码围栏内容（包括 html 语言围栏）、行内标签
与未闭合占位不处理；围栏外的裸 HTML 块（如 `<div>`、`<details>`）也会按模板块
渲染。标签与内容之间留空行时，内部仍作为 Markdown 解析；紧贴标签则整块按 raw
HTML 处理、内部不再解析。块内不参与 render-markdown 的视觉渲染：标题 `#`、列表
符号、`**`、反引号、链接语法都按原样显示；块外照常渲染。

## 二、TOC 侧栏 — aerial.nvim

开关：`<leader>a`（`:AerialToggle`，无 bang = 打开并聚焦）。

> 注意：aerial 新版语义为 `focus = not bang`，`AerialToggle!` 反而是"打开但不聚焦"，
> 与旧版 README 约定相反。

### 侧栏内按键

| 键 | 行为 |
|---|---|
| `j` / `k` | 移动 TOC 光标 |
| `J` / `K` | TOC 移动 + 文档跟滚 |
| `<PageDown>` / `<PageUp>` | 滚动文档整页，焦点留 TOC，章节高亮同步跟踪 |
| `p` | 文档滚到光标章节，不抢焦点（对位） |
| `Enter` | 跳转并聚焦文档 |
| `<C-j>` / `<C-k>` | （全局语义）焦点移到下/上窗口；侧栏内 C-h/j/k/l 四向导航完整 |
| `}` / `{`、`]]` / `[[` | 下/上一个符号；上/下一层级 |
| `o` / `za`、`l` / `h` | 折叠/展开节点（`L` / `H` 递归） |
| `zR` / `zM` | 全展开 / 全折叠 |
| `q` | 关闭侧栏并回到文档 |
| `?` | 显示全部按键帮助 |

`J`/`K`/`<PageUp>`/`<PageDown>` 为本仓库自定义绑定（见
`custom/plugins/aerial.lua` 的 `keymaps` 表）；`<C-j>`/`<C-k>` 显式置空以恢复
全局窗口导航。

### 推荐阅读流（frogmouth 复刻）

1. `<leader>a` 进 TOC → `J`/`K` 快速浏览章节（文档跟滚预览）
2. 章节内 `<PageUp>`/`<PageDown>` 深读内容（焦点不离开目录）
3. 看准后 `Enter` 落地，或继续 `J` 下一章
4. `q` 收工

诊断：`:AerialInfo`（backend 检测）。

## 三、Callout 块编辑 — markdown.lua

所有 markdown buffer（含非 vault 的 GitHub README）生效，visual `<leader>mc`
单一入口，按选区状态分派：

| 选区状态 | 行为 |
|---|---|
| 普通文本 | 弹类型选择器（15 种：note/abstract/info/todo/tip/hint/important/success/question/warning/failure/danger/bug/example/quote，经 `vim.ui.select` 走 telescope 浮窗）→ 首行上提为标题（`> [!type] 首行`），其余行加 `> ` 前缀（空行变 `>`） |
| 已是 callout | 同一选择器变「remove + 类型列表」：remove 剥 `> ` 前缀还原正文（标题降级回正文首行）；选其他类型仅重写 `[!old]` → `[!new]`，保留已有标题 |

- 首行上提为标题后，nvim/Obsidian 以类型色渲染「图标+标题」（render-markdown
  `quote.lua` 自定义标题路径，无需配置）；空首行退化为无标题（图标+类型名）。
- GitHub alerts 无自定义标题概念（标题固定为类型名）：marker 行尾随文本折进
  正文首行渲染，内容不丢、仅无标题色——已知取舍，三方（nvim/Obsidian/GitHub）
  中此格式的最优交集。
- 变换后自动重选新范围，可连续操作（wrap → 改类型 → remove）；单次变换 =
  单次 undo。
- 渲染预览由 render-markdown.nvim 原生支持（normal 模式即见 callout 样式）。
- 测试口径：纯函数 `wrap`/`unwrap` 与 `transform`（绕过 ui.select）支持
  headless 直调，模块导出于 `require('custom.plugins.markdown')`。

## 四、维护与回滚

- **更新插件**：`:lua vim.pack.update({ 'aerial.nvim' })`（render-markdown.nvim 同理），
  lock file（`home/.config/nvim/nvim-pack-lock.json`）自动更新后随仓库提交
- **调优入口**：侧栏宽度 `layout = { min_width = 20 }`；高亮模式 `highlight.mode`；
  位置 `layout.default_direction = 'prefer_left'`
- **回滚**：删 `custom/plugins/{aerial,render-markdown}.lua` +
  `git checkout home/.config/nvim/nvim-pack-lock.json`，跑一次 `./install` 清链接；
  callout 工具同理删 `custom/plugins/markdown.lua` 后清链接（无 lock 条目）

## 五、已知注意点

- 自定义按键必须挂在 `setup({ keymaps = ... })` 表上（callback table 形式）；
  `on_attach` 回调的是**源 buffer**（markdown buffer）的 attach 事件，不是侧栏
  buffer——挂错位置按键会注册进 markdown buffer
- tmux 下 `<PageUp>`/`<PageDown>` 正常透传（进 copy-mode 时归 tmux，属预期）
- 侧栏内 PageUp/PageDown 已重定向为滚文档；滚 TOC 本身用 `j`/`k`、`G`/`gg`
