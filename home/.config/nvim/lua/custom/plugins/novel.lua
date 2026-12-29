local api = vim.api
local group = api.nvim_create_augroup('NovelReader', { clear = true })
local readers = {}
local options = {
  number = false,
  relativenumber = false,
  signcolumn = 'no',
  foldcolumn = '0',
  cursorline = false,
  wrap = true,
  linebreak = true,
  smoothscroll = true,
}
local heading =
  vim.regex [=[\v^[[:space:]　]*\zs(第[0-9０-９零〇一二两三四五六七八九十百千万]+[章回节卷]($|[[:space:]　:：])|(序章|楔子|尾声|后记)[[:space:]　]*$)]=]
local trailing_space = vim.regex [=[\v[[:space:]　]+$]=]
local blank_line = vim.regex [=[\v^[[:space:]　]*$]=]
local paragraph_ns = api.nvim_create_namespace 'novel-paragraph-gaps'
local paragraph_buffers = {}
local insert_keys = { 'i', 'I', 'a', 'A', 'o', 'O', 'R', 'gi', 'gI', 'gR' }

local function refresh_paragraph_gaps(buf)
  api.nvim_buf_clear_namespace(buf, paragraph_ns, 0, -1)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  for i = 1, #lines - 1 do
    if not blank_line:match_str(lines[i]) and not blank_line:match_str(lines[i + 1]) then
      api.nvim_buf_set_extmark(buf, paragraph_ns, i - 1, 0, { virt_lines = { { { '' } } } })
    end
  end
end

local function update_paragraph_scope()
  local wins = {}
  for win in pairs(readers) do
    wins[#wins + 1] = win
  end
  api.nvim__ns_set(paragraph_ns, { wins = wins })
end

local function sync_paragraph_gaps()
  local active = {}
  for _, state in pairs(readers) do
    active[state.buf] = true
  end
  for buf in pairs(paragraph_buffers) do
    if not active[buf] then
      api.nvim_buf_clear_namespace(buf, paragraph_ns, 0, -1)
      paragraph_buffers[buf] = nil
    end
  end
  for buf in pairs(active) do
    if not paragraph_buffers[buf] then
      paragraph_buffers[buf] = true
      refresh_paragraph_gaps(buf)
    end
  end
  update_paragraph_scope()
end

local function chapters(state)
  local tick = api.nvim_buf_get_changedtick(state.buf)
  if state.tick == tick then return state.chapters end
  local result = {}
  for line, text in ipairs(api.nvim_buf_get_lines(state.buf, 0, -1, false)) do
    local start = heading:match_str(text)
    if start then table.insert(result, { line = line, title = text:sub(start + 1, trailing_space:match_str(text)) }) end
  end
  state.tick, state.chapters = tick, result
  return result
end

local function jump(win, line)
  api.nvim_set_current_win(win)
  vim.cmd "normal! m'"
  api.nvim_win_set_cursor(win, { line, 0 })
  vim.cmd 'normal! zvzt'
end

local function step(win, state, direction)
  local line = api.nvim_win_get_cursor(win)[1]
  local entries = chapters(state)
  for i = direction == 1 and 1 or #entries, direction == 1 and #entries or 1, direction do
    local target = entries[i].line
    if (target - line) * direction > 0 then
      jump(win, target)
      return
    end
  end
end

local function sidebar_win(state)
  local side = state.sidebar
  if side and api.nvim_win_is_valid(side.win) and api.nvim_win_get_buf(side.win) == side.buf then return side.win end
end

local function close_sidebar(state)
  local side = sidebar_win(state)
  state.sidebar = nil
  if side then
    if #api.nvim_tabpage_list_wins(api.nvim_win_get_tabpage(side)) == 1 and #api.nvim_list_tabpages() == 1 then
      api.nvim_win_set_buf(side, api.nvim_create_buf(true, false))
    else
      api.nvim_win_close(side, false)
    end
  end
end

local function toggle_sidebar(win, state)
  if sidebar_win(state) then
    close_sidebar(state)
    return
  end
  local entries = chapters(state)
  local tick = state.tick
  if #entries == 0 then
    vim.notify 'Novel: 未识别到章节'
    return
  end

  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  api.nvim_buf_set_lines(buf, 0, -1, false, vim.tbl_map(function(entry) return entry.title end, entries))
  vim.bo[buf].modifiable = false
  local width = math.max(1, math.min(32, math.floor(api.nvim_win_get_width(win) / 2)))
  local side = api.nvim_open_win(buf, true, { split = 'left', win = win, width = width })
  state.sidebar = { win = side, buf = buf }
  local wo = vim.wo[side][0]
  wo.number, wo.relativenumber, wo.signcolumn, wo.wrap, wo.cursorline = false, false, 'no', true, true
  wo.foldcolumn, wo.foldenable = '0', false
  wo.winfixwidth = true
  wo.winbar = '  章节目录'
  local index = 1
  local line = api.nvim_win_get_cursor(win)[1]
  for i, entry in ipairs(entries) do
    if entry.line > line then break end
    index = i
  end
  api.nvim_win_set_cursor(side, { index, 0 })

  local function close()
    close_sidebar(state)
    if readers[win] == state then api.nvim_set_current_win(win) end
  end
  vim.keymap.set('n', 'q', close, { buffer = buf, desc = 'Close novel chapters' })
  vim.keymap.set('n', '<leader>e', close, { buffer = buf, desc = 'Close novel chapters' })
  for _, key in ipairs(insert_keys) do
    vim.keymap.set('n', key, '<Nop>', { buffer = buf, desc = 'Novel: read-only' })
  end
  vim.keymap.set('n', '<CR>', function()
    if readers[win] ~= state then return end
    if tick ~= api.nvim_buf_get_changedtick(state.buf) then
      close()
      toggle_sidebar(win, state)
      return
    end
    jump(win, entries[api.nvim_win_get_cursor(side)[1]].line)
  end, { buffer = buf, desc = 'Jump to novel chapter' })
end

local function unmap(state)
  if not state.maps then return end
  local bo = vim.bo[state.buf]
  bo.readonly, bo.modifiable = state.readonly, state.modifiable
  for lhs, previous in pairs(state.maps) do
    vim.keymap.del('n', lhs, { buffer = state.buf })
    if previous.buffer == 1 then vim.fn.mapset('n', false, previous) end
  end
  state.maps = nil
end

local function map(win, state)
  if state.maps then return end
  local bo = vim.bo[state.buf]
  state.readonly, state.modifiable = bo.readonly, bo.modifiable
  bo.readonly, bo.modifiable = true, false
  state.maps = {}
  local function bind(lhs, rhs, desc)
    state.maps[lhs] = vim.fn.maparg(lhs, 'n', false, true)
    vim.keymap.set('n', lhs, rhs, { buffer = state.buf, desc = desc, silent = true })
  end
  bind('j', 'gj', 'Next screen line')
  bind('k', 'gk', 'Previous screen line')
  for _, key in ipairs(insert_keys) do
    bind(key, '<Nop>', 'Novel: read-only')
  end
  bind('<leader>e', function() toggle_sidebar(win, state) end, 'Toggle novel chapters')
  bind(']c', function() step(win, state, 1) end, 'Next novel chapter')
  bind('[c', function() step(win, state, -1) end, 'Previous novel chapter')
end

local function restore_options(win, state)
  for name, value in pairs(state.options) do
    vim.wo[win][0][name] = value
  end
end

local function stop(win, state, defer)
  readers[win] = nil
  sync_paragraph_gaps()
  unmap(state)
  if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == state.buf then restore_options(win, state) end
  if defer then
    vim.schedule(function() close_sidebar(state) end)
  else
    close_sidebar(state)
  end
end

local function toggle()
  local win = api.nvim_get_current_win()
  if readers[win] then
    stop(win, readers[win])
    return
  end
  local state = { buf = api.nvim_get_current_buf(), options = {} }
  readers[win] = state
  for name, value in pairs(options) do
    state.options[name] = vim.wo[win][0][name]
    vim.wo[win][0][name] = value
  end
  map(win, state)
  sync_paragraph_gaps()
end

local function setup_buffer(buf)
  if vim.bo[buf].buftype == '' and api.nvim_buf_get_name(buf):lower():match '%.txt$' then
    if not vim.b[buf].novel_key then
      vim.keymap.set('n', '<leader>tx', toggle, { buffer = buf, desc = 'Toggle TXT novel reader' })
      vim.b[buf].novel_key = true
    end
  elseif vim.b[buf].novel_key then
    for win, state in pairs(readers) do
      if state.buf == buf then stop(win, state, true) end
    end
    vim.keymap.del('n', '<leader>tx', { buffer = buf })
    vim.b[buf].novel_key = nil
  end
end

-- Mappings and editability are buffer-local, so apply them only while the reader has focus.
local left_reader
api.nvim_create_autocmd('WinLeave', {
  group = group,
  callback = function()
    local win = api.nvim_get_current_win()
    left_reader = readers[win]
    if not left_reader then return end
    unmap(left_reader)
    -- BufLeave also fires when shifting focus to a different window; keep this reader open.
    if left_reader.buffer_leave then
      left_reader.buffer_leave = nil
      for name, value in pairs(options) do
        vim.wo[win][0][name] = value
      end
    end
  end,
})
api.nvim_create_autocmd('WinNew', {
  group = group,
  callback = function()
    local win = api.nvim_get_current_win()
    -- A new split of the reading window inherits its local options, not its mode.
    if left_reader and api.nvim_win_get_buf(win) == left_reader.buf then restore_options(win, left_reader) end
  end,
})
api.nvim_create_autocmd('WinEnter', {
  group = group,
  callback = function()
    local win = api.nvim_get_current_win()
    left_reader = nil
    if readers[win] then map(win, readers[win]) end
  end,
})
api.nvim_create_autocmd('BufLeave', {
  group = group,
  callback = function(args)
    local win = api.nvim_get_current_win()
    local state = readers[win]
    if state and state.buf == args.buf then
      state.buffer_leave = true
      unmap(state)
      restore_options(win, state)
    end
  end,
})
api.nvim_create_autocmd('WinClosed', {
  group = group,
  callback = function(args)
    local win = tonumber(args.match)
    local state = readers[win]
    if state then
      readers[win] = nil
      sync_paragraph_gaps()
      vim.schedule(function() close_sidebar(state) end)
    end
  end,
})
api.nvim_create_autocmd({ 'TextChanged', 'InsertLeave', 'BufReadPost', 'BufWritePost' }, {
  group = group,
  callback = function(args)
    if paragraph_buffers[args.buf] then refresh_paragraph_gaps(args.buf) end
  end,
})
api.nvim_create_autocmd({ 'BufEnter', 'BufFilePost' }, {
  group = group,
  callback = function(args)
    local win = api.nvim_get_current_win()
    local state = readers[win]
    if state and api.nvim_win_get_buf(win) ~= state.buf then stop(win, state, true) end
    setup_buffer(args.buf)
  end,
})
setup_buffer(api.nvim_get_current_buf())

if _G.MiniStatusline then
  local statusline = _G.MiniStatusline
  local section_mode = statusline.section_mode
  statusline.section_mode = function(args)
    local label, hl = section_mode(args)
    local win = api.nvim_get_current_win()
    if readers[win] then return 'Novel', hl end
    for _, state in pairs(readers) do
      if sidebar_win(state) == win then return 'Novel', hl end
    end
    return label, hl
  end
end
