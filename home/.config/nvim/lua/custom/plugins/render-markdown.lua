-- render-markdown.nvim: Markdown 渲染（<leader>tm 切换，insert 模式显示原文）。
-- 标题：nf-md-format_header_1..6 inline；前景链接 tinty 的 base16 语义组（顺序见
-- heading_slots），零硬编码随主题；backgrounds 置空 → 无背景条；无 tinty 保持默认。

vim.pack.add { 'https://github.com/MeanderingProgrammer/render-markdown.nvim' }

-- 08 red, 09 orange, 0A yellow, 0B green, 0C teal, 0D blue, 0E magenta, 0F brown
local heading_slots = { '08', '09', '0A', '0B', '0C', '0D' }

local function heading_hl()
  if vim.fn.hlexists 'tinted_gui08' == 0 then
    return
  end
  for i, slot in ipairs(heading_slots) do
    local link = { link = ('tinted_gui%s'):format(slot) }
    -- 图标/sign（插件组）+ 标题正文（否则模板 @markup.heading → Title 六级同蓝）
    vim.api.nvim_set_hl(0, ('RenderMarkdownH%d'):format(i), link)
    vim.api.nvim_set_hl(0, ('@markup.heading.%d.markdown'):format(i), link)
  end
end

require('render-markdown').setup {
  heading = {
    position = 'inline',
    icons = { '󰉫 ', '󰉬 ', '󰉭 ', '󰉮 ', '󰉯 ', '󰉰 ' },
    backgrounds = {}, -- 无背景条
  },
  checkbox = {
    custom = {
      todo = { raw = '[-]', rendered = '- ', highlight = 'RenderMarkdownTodo' },
      tilde = { raw = '[~]', rendered = '~ ', highlight = 'DiagnosticInfo' },
      important = { raw = '[!]', rendered = '! ', highlight = 'DiagnosticError' },
      deferred = { raw = '[>]', rendered = '> ', highlight = 'DiagnosticWarn' },
    },
  },
}

heading_hl()
-- tinty 切主题 / 手动 :colorscheme hi clear 后重放
vim.api.nvim_create_autocmd('FocusGained', { callback = heading_hl })
vim.api.nvim_create_autocmd('ColorScheme', { callback = heading_hl })

vim.keymap.set('n', '<leader>tm', '<cmd>RenderMarkdown toggle<CR>', { desc = '[T]oggle [M]arkdown render' })
