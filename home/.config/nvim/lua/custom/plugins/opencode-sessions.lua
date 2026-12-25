-- OpenCode 会话模式：左侧会话列表 + 右侧真实 OpenCode TUI。
-- 实现在 custom/opencode_sessions/init.lua；无外部依赖。
-- 独立命令见 ~/.local/bin/ocn；<leader>ts 在当前会话与文件编辑之间切换会话模式。

local sessions = require 'custom.opencode_sessions'

sessions.setup {}

vim.keymap.set('n', '<leader>ts', function() require('custom.opencode_sessions').toggle() end, { desc = '[T]oggle OpenCode [S]essions', silent = true })

local function restart()
  local current = require 'custom.opencode_sessions'
  if current.active() then
    current.restart()
  else
    vim.cmd 'restart'
  end
end
for _, lhs in ipairs { '<leader>R', '<leader><S-R>' } do
  vim.keymap.set('n', lhs, restart, { desc = '[R]estart workspace / Neovim', silent = true })
end
