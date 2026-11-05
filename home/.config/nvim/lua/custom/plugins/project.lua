-- Project.nvim: 项目历史 + :Telescope projects 切换（DrKJeff16 维护 fork）
-- https://github.com/DrKJeff16/project.nvim
-- <leader>sp 打开项目选择器；picker 内 f=找文件 s=live grep w=改 cwd d=删除
--       n=重命名 r=最近文件 b=浏览；无 session 集成（fd 不装也能用）。
-- 打开 git root 内的文件即自动记录该项目，历史存于 stdpath('data')。
-- Smart rooter：manual_mode 关闭内置自动 cd，由下方 autocmd 接管——文件的项目根在
--       cwd 之下（嵌套 git 仓库）时保持 cwd 不动（telescope 搜索外层仓库）；文件在
--       cwd 之外时仍自动 cd 到其项目根并记录历史。

vim.pack.add { 'https://github.com/DrKJeff16/project.nvim' }

require('project').setup {
  manual_mode = true, -- 关闭内置自动 chdir，由下方 smart autocmd 接管
  telescope = {
    sort = 'newest', -- 最近使用的项目排前
    tilde = true, -- 路径显示为 ~/...
  },
}

require('telescope').load_extension 'projects'

local Core = require 'project.core'
local under = function(path, dir)
  if dir == '/' then
    return true
  end
  return path == dir or path:sub(1, #dir + 1) == dir .. '/'
end
vim.api.nvim_create_autocmd('BufEnter', {
  group = vim.api.nvim_create_augroup('project-smart-chdir', { clear = true }),
  callback = function(ev)
    if vim.bo[ev.buf].buftype ~= '' or vim.api.nvim_buf_get_name(ev.buf) == '' then
      return
    end
    local root, method = Core.get_project_root(ev.buf)
    if not root then
      return
    end
    root = vim.fs.normalize(root)
    local cwd = vim.fs.normalize(vim.uv.cwd() or '')
    if cwd ~= '' and under(root, cwd) then
      -- 项目根等于 cwd 时仍记录历史（set_pwd 内部不会重复 cd）；严格在 cwd 之下则跳过
      if root == cwd then
        Core.set_pwd(root, method or 'smart', ev.buf)
      end
      return
    end
    Core.set_pwd(root, method or 'smart', ev.buf)
  end,
})

vim.keymap.set('n', '<leader>sp', '<Cmd>Telescope projects<CR>', { desc = '[S]earch [P]rojects' })
