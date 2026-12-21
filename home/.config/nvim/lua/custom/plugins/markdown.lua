-- Markdown callout 块编辑（纯 Lua 零依赖，所有 markdown buffer 生效）
-- visual <leader>mc：选区行 → callout 块。非 callout 选区弹类型选择器
-- （vim.ui.select，已被 telescope-ui-select 接管），首行上提为 [!type] 后的
-- 标题，其余行加 "> " 前缀（空行变 ">"）；已是 callout 的选区同一入口变
-- 「改类型 / 移除」（改类型保留已有标题；移除剥前缀，标题降级回正文首行，
-- wrap→unwrap 往返无损）。
-- 首行上提为标题：nvim/Obsidian 以类型色渲染「图标+标题」（render-markdown
-- quote.lua 自定义标题路径）；空首行退化为无标题。GitHub alerts 无自定义
-- 标题概念，marker 行尾随文本折进正文首行渲染（内容不丢，仅无标题色），
-- 已知取舍。渲染由 render-markdown.nvim 原生支持，无需额外配置。

local CALLOUT_TYPES = {
  'note', 'abstract', 'info', 'todo', 'tip', 'hint', 'important', 'success',
  'question', 'warning', 'failure', 'danger', 'bug', 'example', 'quote',
}
local REMOVE = 'remove'
local HEADER_PATTERN = '^>%s*%[!([%w-]+)%]'

local M = { types = CALLOUT_TYPES }

M.wrap = function(lines, ctype)
  local has_title = lines[1] ~= nil and lines[1] ~= ''
  local header = '> [!' .. ctype .. ']'
  if has_title then header = header .. ' ' .. lines[1] end
  local out = { header }
  -- 无标题时空首行保留为正文行（wrap→unwrap 往返不丢行）
  for i = has_title and 2 or 1, #lines do
    out[#out + 1] = lines[i] == '' and '>' or '> ' .. lines[i]
  end
  return out
end

M.unwrap = function(lines)
  local title = lines[1]:match '^>%s*%[![%w-]+%]%s+(%S.*)$'
  local out = {}
  if title then out[1] = title end
  for i = 2, #lines do
    out[#out + 1] = lines[i]:gsub('^>%s?', '')
  end
  return out
end

--- 对 buf 的 s..e 行（1-based，含端点）执行一次 callout 变换并返回新末行。
--- action: 'wrap'（需 ctype）| 'unwrap' | 'retype'（需 ctype，保留标题）。
--- 单次 nvim_buf_set_lines 调用 = 单次 undo；头部测试绕过 ui.select 直调本函数。
M.transform = function(buf, s, e, action, ctype)
  local lines = vim.api.nvim_buf_get_lines(buf, s - 1, e, false)
  local new_lines
  if action == 'wrap' then
    new_lines = M.wrap(lines, ctype)
  elseif action == 'unwrap' then
    new_lines = M.unwrap(lines)
  else
    new_lines = vim.list_extend({}, lines)
    new_lines[1] = (lines[1]:gsub('^>%s*%[![%w-]+%]', '> [!' .. ctype .. ']', 1))
  end
  vim.api.nvim_buf_set_lines(buf, s - 1, e, false, new_lines)
  return s + #new_lines - 1
end

local function callout()
  local buf = vim.api.nvim_get_current_buf()
  -- visual 模式映射回调里 line('v') = 选区起点、line('.') = 光标行
  local s, e = vim.fn.line 'v', vim.fn.line '.'
  if s > e then s, e = e, s end
  local existing = (vim.api.nvim_buf_get_lines(buf, s - 1, s, false))[1]:match(HEADER_PATTERN)

  local items = {}
  if existing then items[#items + 1] = REMOVE end
  vim.list_extend(items, CALLOUT_TYPES)

  vim.ui.select(items, {
    prompt = existing and ('Callout [!' .. existing .. '] — change type or remove') or 'Callout type',
    format_item = function(item) return item == existing and (item .. '  ← current') or item end,
  }, function(choice)
    if not choice then return end
    local new_end
    if not existing then
      new_end = M.transform(buf, s, e, 'wrap', choice)
    elseif choice == REMOVE then
      new_end = M.transform(buf, s, e, 'unwrap')
    else
      new_end = M.transform(buf, s, e, 'retype', choice)
    end
    -- 重选变换后的范围，便于连续操作（改类型 → 移除）
    vim.cmd.normal { ('%dGV%dG'):format(s, new_end), bang = true }
  end)
end

--- 将 TSV 行（首行表头）转换为 Markdown 表格行。
M.table = function(lines)
  if #lines == 0 then return {} end
  local rows = {}
  local cols = 0
  for i, line in ipairs(lines) do
    rows[i] = vim.split(line, '\t', { plain = true })
    cols = math.max(cols, #rows[i])
  end
  for _, row in ipairs(rows) do
    for i = #row + 1, cols do row[i] = '' end
    for i, cell in ipairs(row) do row[i] = cell:gsub('|', '\\|') end
  end
  local out = { '| ' .. table.concat(rows[1], ' | ') .. ' |' }
  local separator = {}
  for i = 1, cols do separator[i] = '---' end
  out[2] = '| ' .. table.concat(separator, ' | ') .. ' |'
  for i = 2, #rows do
    out[#out + 1] = '| ' .. table.concat(rows[i], ' | ') .. ' |'
  end
  return out
end

local function markdown_table()
  local buf = vim.api.nvim_get_current_buf()
  local s, e = vim.fn.line 'v', vim.fn.line '.'
  if s > e then s, e = e, s end
  local lines = vim.api.nvim_buf_get_lines(buf, s - 1, e, false)
  local new_lines = M.table(lines)
  vim.api.nvim_buf_set_lines(buf, s - 1, e, false, new_lines)
  local new_end = s + #new_lines - 1
  vim.cmd.normal { ('%dGV%dG'):format(s, new_end), bang = true }
end

local function checkbox_enter()
  local line = vim.api.nvim_get_current_line()
  local bullet, text = line:match '^(%s*%-%s+)(%S.*)$'
  local col, state = line:match '^%s*[-+*]%s+%[()([ xX])%]%f[%s%z]'
  if not col then col, state = line:match '^%s*%d+[.)]%s+%[()([ xX])%]%f[%s%z]' end
  if col and vim.bo.modifiable then
    if bullet and state ~= ' ' then
      local body = text:sub(4):gsub('^%s+', '')
      vim.api.nvim_set_current_line(body == '' and bullet:match('^%s*%-') or bullet .. body)
    else
      local row = vim.api.nvim_win_get_cursor(0)[1] - 1
      vim.api.nvim_buf_set_text(0, row, col - 1, row, col, { state == ' ' and 'x' or ' ' })
    end
  elseif vim.bo.modifiable and bullet and not text:match '^%[[~!>%-]%]%f[%s%z]' then
    local row = vim.api.nvim_win_get_cursor(0)[1] - 1
    vim.api.nvim_buf_set_text(0, row, #bullet, row, #bullet, { '[ ] ' })
  elseif vim.bo.modifiable and line:match '^%s*%-%s*$' then
    vim.api.nvim_set_current_line(line:match('^%s*%-') .. ' [ ]')
  else
    vim.cmd.normal { vim.v.count1 .. vim.keycode '<CR>', bang = true }
  end
end

local function list_enter()
  local line = vim.api.nvim_get_current_line()
  if vim.fn.pumvisible() == 0 and vim.api.nvim_win_get_cursor(0)[2] == #line then
    local indent, marker, text = line:match '^(%s*)([-+*])%s+(.*)$'
    if not marker then
      local number, delimiter
      indent, number, delimiter, text = line:match '^(%s*)(%d+)([.)])%s+(.*)$'
      if number and #number <= 9 then marker = (tonumber(number) + 1) .. delimiter end
    end
    if marker then
      local task = text:match '^%[[ xX~!>%-]%]%f[%s%z]%s*(.*)$'
      local clear_line = '<Cmd>normal! 0"_D<CR>'
      if (task or text) == '' then return vim.keycode(clear_line) end
      indent = indent:gsub('\t', '<C-v><Tab>')
      return vim.keycode('<CR>' .. clear_line .. indent .. marker .. (task and ' [ ] ' or ' '))
    end
  end
  -- 普通回车仍交给全局的 autopairs 逻辑。
  local pairs = package.loaded['nvim-autopairs']
  return pairs and pairs.completion_confirm() or vim.keycode '<CR>'
end

vim.api.nvim_create_autocmd('FileType', {
  pattern = 'markdown',
  group = vim.api.nvim_create_augroup('markdown-callout', { clear = true }),
  callback = function(args)
    vim.keymap.set('x', '<leader>mc', callout, {
      buffer = args.buf,
      desc = '[M]arkdown [c]allout: wrap / change type / remove',
    })
    vim.keymap.set('x', '<leader>mt', markdown_table, {
      buffer = args.buf,
      desc = '[M]arkdown [t]able: TSV → table',
    })
    -- Obsidian 笔记在 BufEnter 时会绑定自己的 Enter 智能动作。
    if not vim.b[args.buf].obsidian_buffer then
      vim.keymap.set('n', '<CR>', checkbox_enter, { buffer = args.buf, desc = '[M]arkdown toggle checkbox' })
    end
    vim.keymap.set('i', '<CR>', list_enter, {
      buffer = args.buf,
      expr = true,
      replace_keycodes = false,
      desc = '[M]arkdown continue list',
    })
  end,
})

return M
