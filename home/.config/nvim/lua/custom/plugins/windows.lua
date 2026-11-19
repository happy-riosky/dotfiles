-- tmux-like 窗口管理（对齐 .vimrc）：
-- 交换走 buffer 互换（窗口局部选项留在原槽位）；候选只取正常 split 的
-- winnr 列表再环形步进——浮窗（lazygit/toggleterm float，winnr 靠后）
-- 天然不参与，当前窗口自身是浮窗或不足两个 split 时 no-op。

local function split_winnrs()
  local wins = {}
  for i = 1, vim.fn.winnr '$' do
    local id = vim.fn.win_getid(i)
    if id ~= 0 and vim.api.nvim_win_get_config(id).relative == '' then
      wins[#wins + 1] = i
    end
  end
  return wins
end

local function show(win, buf)
  return pcall(vim.fn.win_execute, win, 'buffer ' .. buf)
end

local function swap_window(dir)
  local wins = split_winnrs()
  local idx = vim.fn.index(wins, vim.fn.winnr()) -- 0-based
  if #wins < 2 or idx == -1 then
    return
  end
  local target = wins[(idx + dir) % #wins + 1]
  local cur_win = vim.api.nvim_get_current_win()
  local target_win = vim.fn.win_getid(target)
  local cur_buf = vim.fn.winbufnr(0)
  local target_buf = vim.fn.winbufnr(target)
  if show(target_win, cur_buf) and show(cur_win, target_buf) then
    vim.api.nvim_set_current_win(target_win)
  else
    show(target_win, target_buf) -- 回滚半程交换（首步即败时为 no-op）
  end
end

local function zoom_toggle()
  if vim.t.zoom_src then
    local src = vim.t.zoom_src
    vim.t.zoom_src = nil
    vim.cmd('tabclose | tabnext ' .. src)
  else
    local src = vim.fn.tabpagenr()
    vim.cmd 'tab split'
    vim.t.zoom_src = src
  end
end

vim.keymap.set('n', '<C-w>{', function() swap_window(-1) end, { desc = 'Swap split with previous' })
vim.keymap.set('n', '<C-w>}', function() swap_window(1) end, { desc = 'Swap split with next' })
vim.keymap.set('n', '<leader>tz', zoom_toggle, { desc = 'Zoom split toggle (own tab)' })
