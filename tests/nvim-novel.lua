-- Run from the repository root: nvim --headless -u NONE -i NONE -l tests/nvim-novel.lua
local api = vim.api
local function eq(expected, actual) assert(vim.deep_equal(expected, actual), ('expected %s, got %s'):format(vim.inspect(expected), vim.inspect(actual))) end

local function keys(input) api.nvim_feedkeys(api.nvim_replace_termcodes(input, true, false, true), 'xt', false) end

vim.g.mapleader = ' '
_G.MiniStatusline = { section_mode = function() return 'Normal', 'MiniStatuslineModeNormal' end }
local function mode() return (MiniStatusline.section_mode {}) end
local explorer = 0
vim.keymap.set('n', '<leader>e', function() explorer = explorer + 1 end)
vim.opt.runtimepath:prepend 'home/.config/nvim'
require 'custom.plugins.novel'

vim.cmd 'file notes.md'
eq('', vim.fn.maparg('<leader>tx', 'n'))

local fixed_wraps = {}
api.nvim_create_user_command('Wrapwidth', function() table.insert(fixed_wraps, api.nvim_buf_get_name(0)) end, { nargs = 1 })
local pack_add = vim.pack.add
vim.pack.add = function() end
require 'custom.plugins.wrapwidth'
vim.pack.add = pack_add
vim.cmd 'edit novel.txt'
eq({}, fixed_wraps)
local book = api.nvim_get_current_buf()
local reader = api.nvim_get_current_win()
local text = {
  '序章',
  ('从前有座山，山里有座庙。'):rep(40),
  '第三章讲的是他们的往事。',
  '第12章：归来',
  '  第一百零八回 ',
  '第一个人走进门。',
  '　尾声',
}
api.nvim_buf_set_lines(book, 0, -1, false, text)
vim.bo.modified = false
vim.wo.number = true
vim.wo.wrap = false
vim.wo.cursorline = true
vim.wo.smoothscroll = false
vim.keymap.set('n', 'j', 'G', { buffer = book })
keys '<leader>tx'
eq(false, vim.wo.number)
eq(true, vim.wo.wrap)
eq(false, vim.wo.cursorline)
eq(true, vim.wo.smoothscroll)
eq('Novel', mode())
eq(true, vim.bo.readonly)
eq(false, vim.bo.modifiable)
eq(false, pcall(api.nvim_buf_set_lines, book, 0, 1, false, { '不能编辑' }))
vim.v.errmsg = ''
keys 'iIaAoORgigIgR'
eq('', vim.v.errmsg)
api.nvim_win_set_cursor(reader, { 2, 0 })
keys 'j'
eq(2, vim.fn.line '.')
assert(api.nvim_win_get_cursor(reader)[2] > 0)
keys '<leader>e'
local sidebar = api.nvim_get_current_win()
assert(sidebar ~= reader)
eq('Novel', mode())
keys 'i'
eq('', vim.v.errmsg)
eq(1, vim.fn.line '.')
eq('', vim.fn.maparg('<leader>tx', 'n'))
eq({ '序章', '第12章：归来', '第一百零八回', '尾声' }, api.nvim_buf_get_lines(0, 0, -1, false))
keys 'j<CR>'
eq(reader, api.nvim_get_current_win())
eq(4, vim.fn.line '.')
assert(api.nvim_win_is_valid(sidebar))
keys ']c'
eq(5, vim.fn.line '.')
keys ']c]c'
eq(7, vim.fn.line '.')
keys '[c'
eq(5, vim.fn.line '.')
keys '<leader>e'
assert(not api.nvim_win_is_valid(sidebar))
keys '<leader>e'
eq(3, vim.fn.line '.')
keys 'q'
eq(reader, api.nvim_get_current_win())

vim.cmd 'vsplit'
local other = api.nvim_get_current_win()
eq(book, api.nvim_get_current_buf())
eq('Normal', mode())
eq(false, vim.bo.readonly)
eq(true, vim.bo.modifiable)
eq('', vim.fn.maparg('i', 'n'))
eq(true, vim.wo.number)
eq(false, vim.wo.wrap)
eq('G', vim.fn.maparg('j', 'n'))
keys '<leader>e'
eq(1, explorer)
vim.cmd 'enew'
vim.cmd 'file other.md'
api.nvim_set_current_win(reader)
eq(false, vim.wo.number)
eq(true, vim.wo.wrap)
api.nvim_set_current_win(other)
api.nvim_set_current_win(reader)
eq(false, vim.wo.number)
keys '<leader>e<leader>e'
eq(reader, api.nvim_get_current_win())
eq(2, #api.nvim_list_wins())
keys '<leader>tx'
eq('Normal', mode())
eq(true, vim.wo.cursorline)
eq(false, vim.wo.smoothscroll)
eq(false, vim.bo.readonly)
eq(true, vim.bo.modifiable)
eq(true, vim.wo.number)
eq(false, vim.wo.wrap)
eq('G', vim.fn.maparg('j', 'n'))
keys '<leader>e'
eq(2, explorer)
eq(text, api.nvim_buf_get_lines(book, 0, -1, false))
eq(false, vim.bo.modified)

api.nvim_win_close(other, false)
keys '<leader>tx<leader>e'
sidebar = api.nvim_get_current_win()
api.nvim_set_current_win(reader)
vim.cmd 'enew'
assert(vim.wait(500, function() return not api.nvim_win_is_valid(sidebar) end))
eq('', vim.fn.maparg('<leader>tx', 'n'))
vim.cmd('buffer ' .. book)
eq(true, vim.wo.number)
eq(false, vim.wo.wrap)
keys '<leader>tx<leader>e'
sidebar = api.nvim_get_current_win()
api.nvim_win_close(reader, false)
-- Keep another window available for closing the orphaned sidebar.
vim.cmd 'new'
assert(vim.wait(500, function() return not api.nvim_win_is_valid(sidebar) end))

vim.cmd 'file empty.txt'
vim.bo.readonly = true
vim.bo.modifiable = false
keys '<leader>tx<leader>e'
eq(1, #api.nvim_list_wins())
vim.cmd 'file renamed.md'
eq('', vim.fn.maparg('<leader>tx', 'n'))
eq(true, vim.bo.readonly)
eq(false, vim.bo.modifiable)
vim.cmd 'edit code.lua'
eq(vim.fn.fnamemodify('code.lua', ':p'), fixed_wraps[#fixed_wraps])

vim.cmd 'edit spacing.txt'
local spaced = api.nvim_get_current_buf()
api.nvim_buf_set_lines(spaced, 0, -1, false, { '第一段', '', '第二段', '第三段' })
vim.bo.modified = false
local spaced_reader = api.nvim_get_current_win()
vim.cmd 'vsplit'
local spaced_normal = api.nvim_get_current_win()
assert(spaced_reader ~= spaced_normal)
api.nvim_set_current_win(spaced_reader)
keys '<leader>tx'
vim.cmd.redraw()
eq(5, api.nvim_win_text_height(spaced_reader, {}).all)
eq(4, api.nvim_win_text_height(spaced_normal, {}).all)
api.nvim_win_set_cursor(spaced_reader, { 3, 0 })
keys 'gj'
eq(4, vim.fn.line '.')
keys '<leader>tx'
vim.cmd.redraw()
eq(4, api.nvim_win_text_height(spaced_reader, {}).all)
eq(4, api.nvim_win_text_height(spaced_normal, {}).all)
eq({ '第一段', '', '第二段', '第三段' }, api.nvim_buf_get_lines(spaced, 0, -1, false))
print 'nvim novel: ok'
