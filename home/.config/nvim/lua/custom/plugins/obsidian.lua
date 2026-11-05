-- Obsidian vault 集成（https://github.com/obsidian-nvim/obsidian.nvim，epwalsh 版的活跃 fork）
-- 多 vault：进入 vault 内 markdown buffer 时自动按 .obsidian 根切换 workspace。
-- vault 列表按本机存在性过滤；无 vault 的机器（server/Termux）整模块跳过。
-- 渲染已由 render-markdown.nvim 承担（上游检测到它时也会自动跳过自带 UI）。
-- 补全走上游内置 LSP，blink.cmp 无需额外配置（[[ 链接/标签补全可用）。
-- 命令为 :Obsidian <subcommand> 风格（legacy_commands = false）；模板放各 vault 的 templates/。
-- macOS 贴图命令 :Obsidian paste_img 需 brew install pngpaste。

local vaults = {
  { name = 'agentic-wiki', path = '~/Documents/llm-wiki/agentic-wiki' },
  { name = 'Life', path = '~/Documents/Obsidian/Life/Life' },
  { name = 'Computer', path = '~/Documents/Obsidian/Computer' },
  { name = 'sisyphus', path = '~/Documents/Obsidian/sisyphus' },
}

local workspaces = {}
for _, vault in ipairs(vaults) do
  if vim.uv.fs_stat(vim.fn.expand(vault.path)) then table.insert(workspaces, { name = vault.name, path = vault.path }) end
end

if #workspaces == 0 then return end

vim.pack.add { { src = 'https://github.com/obsidian-nvim/obsidian.nvim', version = vim.version.range '3.*' } }

-- fork 不再默认提供 gf 跟链与 <leader>ch 切 checkbox 的 buffer-local 映射，进笔记时补回；
-- <cr> 智能动作（跟链/切 checkbox/标签）与 ]o/[o 链接跳转由上游默认提供
vim.api.nvim_create_autocmd('User', {
  pattern = 'ObsidianNoteEnter',
  group = vim.api.nvim_create_augroup('obsidian-note-enter', { clear = true }),
  callback = function()
    vim.keymap.set('n', 'gf', '<cmd>Obsidian follow_link<CR>', { buffer = true, desc = '[O]bsidian follow link' })
    vim.keymap.set('n', '<leader>ch', '<cmd>Obsidian toggle_checkbox<CR>', { buffer = true, desc = '[O]bsidian toggle checkbox' })
  end,
})

require('obsidian').setup {
  workspaces = workspaces,
  -- 默认 zettel_id 生成「时间戳-随机字母」文件名、输入只进 alias；改用 title slug 做文件名
  note_id_func = require('obsidian.builtin').title_id,
  legacy_commands = false,
  templates = { folder = 'templates' },
  picker = { name = 'telescope.nvim' },
  ui = { enable = false },
}

-- 全局命令入口集中在前缀 <leader>o
vim.keymap.set('n', '<leader>oo', '<cmd>Obsidian quick_switch<CR>', { desc = '[O]bsidian quick switch note' })
vim.keymap.set('n', '<leader>os', '<cmd>Obsidian search<CR>', { desc = '[O]bsidian [s]earch notes' })
vim.keymap.set('n', '<leader>on', '<cmd>Obsidian new<CR>', { desc = '[O]bsidian [n]ew note' })
vim.keymap.set('n', '<leader>od', '<cmd>Obsidian today<CR>', { desc = '[O]bsidian [d]aily note (today)' })
vim.keymap.set('n', '<leader>ob', '<cmd>Obsidian backlinks<CR>', { desc = '[O]bsidian [b]acklinks' })
vim.keymap.set('n', '<leader>ow', '<cmd>Obsidian workspace<CR>', { desc = '[O]bsidian switch [w]orkspace (vault)' })

if vim.fn.executable 'pngpaste' == 1 then
  vim.keymap.set('n', '<leader>oi', '<cmd>Obsidian paste_img<CR>', { desc = '[O]bsidian paste [i]mage from clipboard' })
end
