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

## Markdown 与 Obsidian 的兼容取舍

渲染、目录大纲和 Obsidian 行为分别由 `lua/custom/plugins/` 中的对应模块持有。
callout 编辑使用 marker 行后的首行作为标题：Neovim 与 Obsidian 能保留该标题的
类型色，而 GitHub alerts 会把它折入正文。选择这一格式是为了让三方都保留内容，
不是没有代价的统一渲染承诺。

模板、checkbox、侧栏和补全若出现异常，应直接检查对应模块及插件文档；文档不再
维护一份可能落后于自动加载目录和上游 API 的功能清单。
