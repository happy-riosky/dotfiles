# Neovim 维护笔记

配置位于 `home/.config/nvim/`，自定义模块由 `lua/custom/plugins/init.lua` 自动
发现；插件、键位、主题回退和集成开关不在文档中另列清单。Neovim 需要支持配置
所用的 `vim.pack` API，插件不经过仓库的通用 `scripts/plugins` 安装。

## 更新与移除插件

插件来源和 revision 以 `nvim-pack-lock.json` 及配置中的 `vim.pack.add` 为准。
更新后应一起审查 lockfile；离线查看和实际更新分别可使用：

```vim
:lua vim.pack.update(nil, { offline = true })
:lua vim.pack.update()
```

只删除 `vim.pack.add` 配置行并不会删除磁盘克隆。移除插件还需执行：

```vim
:lua vim.pack.del({ 'name' })
```

否则残留克隆可能在下一次启动的 lock repair 中重新补回 lockfile。安装状态按机器
隔离，因此每台存在该克隆的机器都要分别清理。前置条件异常时从
`:checkhealth kickstart` 开始检查。

## TXT 小说阅读

在 `.txt` 文件窗口按 `<leader>tx` 开启或退出阅读模式。阅读窗口为只读，左下角显示
`Novel`；同一文件的普通分屏仍可编辑。阅读时，`j` / `k`
按显示行移动，`[c` / `]c` 跳到上一章 / 下一章。`<leader>e` 切换章节侧栏，
侧栏中按回车跳到该章并返回正文，按 `q` 关闭。退出阅读模式后，`<leader>e`
仍然打开 Neo-tree。

目录识别 `第一章 初见`、`第12章：归来`、`第一百零八回` 等独立标题行，以及独占
一行的 `序章`、`楔子`、`尾声`、`后记`。章号后如有标题，用空格或冒号隔开，
避免把「第三章讲的是……」之类的正文识别为标题。

`.txt` 不使用固定 100 列的虚拟折行，避免长篇小说在开关侧栏时重排全文；阅读模式
改用 Neovim 原生折行，随窗口宽度调整。相邻段落间会显示一行虚拟空行，原文已有的
空行不会重复添加；这只影响阅读窗口的显示，不修改 TXT，也不影响普通分屏。

## Markdown 与 Obsidian 的兼容取舍

渲染、目录大纲和 Obsidian 行为分别由 `lua/custom/plugins/` 中的对应模块持有。
callout 编辑使用 marker 行后的首行作为标题：Neovim 与 Obsidian 能保留该标题的
类型色，而 GitHub alerts 会把它折入正文。选择这一格式是为了让三方都保留内容，
不是没有代价的统一渲染承诺。

模板、checkbox、侧栏和补全若出现异常，应直接检查对应模块及插件文档；文档不再
维护一份可能落后于自动加载目录和上游 API 的功能清单。
