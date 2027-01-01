local dir = vim.fn.getcwd() .. '/home'
local other_dir = vim.fn.getcwd() .. '/tests'
local sessions = {
  { id = 'ses_initial', title = 'Initial session', location = { directory = dir }, time = { updated = 3 } },
  { id = 'ses_other', title = 'Other session', location = { directory = other_dir }, time = { updated = 2 } },
  { id = 'ses_missing', title = 'Missing directory', time = { updated = 1 } },
}
local terminals, warnings = {}, {}
local lazygit_cwd
vim.api.nvim_create_user_command('LazyGit', function() lazygit_cwd = vim.w.lazygit_cwd end, {})
local deletions = {}
local renames = {}
local fail_terminal = false
local fail_delete = false
local fail_rename = false
local rename_prompt, rename_input

vim.ui.input = function(opts, callback)
  rename_prompt = opts
  callback(rename_input)
end

vim.notify = function(msg, level)
  if level >= vim.log.levels.WARN then warnings[#warnings + 1] = msg end
end
vim.fn.exepath = function(name) return name end
vim.fn.termopen = function(args, opts)
  terminals[#terminals + 1] = { args = args, cwd = opts.cwd }
  return fail_terminal and -1 or 1
end
vim.system = function(args)
  local function result(stdout)
    return { wait = function() return { code = 0, stdout = stdout } end }
  end
  if args[1] == 'opencode' then
    return result(args[3] == 'start' and 'http://localhost' or 'fake-password')
  end
  if vim.fn.index(args, 'DELETE') >= 0 then
    local id = assert(args[#args]:match '/api/session/(ses_%w+)$')
    deletions[#deletions + 1] = id
    if fail_delete then return result '500' end
    sessions = vim.tbl_filter(function(session) return session.id ~= id end, sessions)
    return result '204'
  end
  if vim.fn.index(args, 'PATCH') >= 0 then
    local id = assert(args[#args]:match '/api/session/(ses_%w+)$')
    assert(vim.fn.index(args, 'Content-Type: application/json') >= 0)
    local body = vim.json.decode(args[vim.fn.index(args, '--data-binary') + 2])
    renames[#renames + 1] = { id = id, title = assert(body.title) }
    if fail_rename then return result '404' end
    for _, session in ipairs(sessions) do
      if session.id == id then session.title = body.title end
    end
    return result '204'
  end
  if args[#args] == 'http://localhost/api/session' then
    assert(vim.fn.index(args, '-G') >= 0, 'opening the start screen must not create a session')
    return result(vim.json.encode { data = sessions })
  end
  return result '{"data":{}}'
end

local workspace = dofile 'home/.config/nvim/lua/custom/opencode_sessions/init.lua'
workspace.setup { poll_ms = 0 }
workspace.open()
local sidebar = vim.api.nvim_get_current_win()
local buf = vim.api.nvim_win_get_buf(sidebar)
local main = vim.api.nvim_tabpage_list_wins(0)[2]
local initial_terminal = vim.api.nvim_win_get_buf(main)

for _, target in ipairs { buf, initial_terminal } do
  local has_refresh
  for _, mapping in ipairs(vim.api.nvim_buf_get_keymap(target, 'n')) do
    if mapping.desc == 'Refresh sessions' then
      assert(mapping.lhs == 'R' or mapping.lhs:upper() == '<S-R>', 'refresh must only use R')
      has_refresh = has_refresh or mapping.lhs == 'R'
    end
  end
  assert(has_refresh, 'R must refresh sessions')
end

local function press(key)
  vim.api.nvim_set_current_win(sidebar)
  local mapping = vim.fn.maparg(key, 'n', false, true)
  assert(mapping.buffer == 1 and mapping.callback, 'missing sidebar mapping: ' .. key)
  mapping.callback()
end

local function select_line(text)
  vim.api.nvim_set_current_win(sidebar)
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if line:find(text, 1, true) then
      vim.api.nvim_win_set_cursor(sidebar, { i, 0 })
      return
    end
  end
  error('missing sidebar line: ' .. text)
end

select_line 'Other session'
local original_row = vim.api.nvim_win_get_cursor(sidebar)[1]
press 'p'
local pinned_row = vim.api.nvim_win_get_cursor(sidebar)[1]
assert(pinned_row < original_row and vim.api.nvim_get_current_line():find('Other session', 1, true), 'pinning must follow the session')
press 'p'
assert(vim.api.nvim_win_get_cursor(sidebar)[1] == pinned_row, 'unpinning must keep the list position')
assert(vim.api.nvim_get_current_line():find('Initial session', 1, true), 'unpinning must restore the normal order')

select_line 'Other session'
press 'n'
assert(vim.deep_equal(terminals[2], { args = { 'opencode' }, cwd = other_dir }))
assert(vim.api.nvim_get_current_win() ~= sidebar, 'start screen should receive focus')
press 'R'
assert(#terminals == 2, 'refresh must not replace the start screen')

select_line 'Missing directory'
press 'n'
assert(#terminals == 2 and #warnings == 1)

press 't'
select_line 'home  (1)'
press 'zc'
press 'n'
assert(vim.deep_equal(terminals[3], { args = { 'opencode' }, cwd = dir }))

fail_terminal = true
press 'n'
assert(#terminals == 4 and #warnings == 2 and vim.api.nvim_get_current_win() == sidebar)
fail_terminal = false
press 'zo'
select_line 'Other session'
press '<leader>gg'
assert(lazygit_cwd == other_dir, 'lazygit must open in the selected session directory')
select_line 'Initial session'
press '<CR>'
assert(#terminals == 4 and vim.api.nvim_win_get_buf(main) == initial_terminal)
local deleted_terminal = vim.api.nvim_win_get_buf(main)
vim.api.nvim_buf_set_lines(deleted_terminal, 0, -1, false, { 'Unsent draft' })
vim.bo[deleted_terminal].modified = false
select_line 'Other session'
press '<CR>'
local other_terminal = vim.api.nvim_win_get_buf(main)
assert(other_terminal ~= deleted_terminal)
assert(vim.deep_equal(terminals[5], { args = { 'opencode', '--session', 'ses_other' }, cwd = other_dir }))
select_line 'Initial session'
press '<CR>'
assert(#terminals == 5 and vim.api.nvim_win_get_buf(main) == deleted_terminal, 'switching back must reuse the terminal')
assert(vim.api.nvim_buf_get_lines(deleted_terminal, 0, -1, false)[1] == 'Unsent draft')

local function has_delete_prompt()
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n'):find('Press d again to confirm', 1, true) ~= nil
end

press 'd'
assert(#deletions == 0, 'first d must not delete')
assert(has_delete_prompt(), 'first d must show the delete prompt')
press 'k'
assert(not has_delete_prompt(), 'moving selection must clear the delete prompt')
press 'j'
press 'd'
assert(#deletions == 0, 'moving selection must cancel confirmation')
press '<Esc>'
assert(not has_delete_prompt(), 'Escape must clear the delete prompt')
press 'd'
assert(#deletions == 0, 'Escape must cancel confirmation')
assert(has_delete_prompt(), 'pressing d again must show the delete prompt again')
press 'd'
assert(vim.deep_equal(deletions, { 'ses_initial' }))
assert(vim.api.nvim_win_get_buf(main) ~= deleted_terminal, 'the deleted session must no longer be open')
assert(not vim.api.nvim_buf_is_valid(deleted_terminal), 'the deleted session terminal must be released')
assert(not table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n'):find('Initial session', 1, true))

select_line 'tests  (1)'
press 'd'
press 'd'
assert(#deletions == 1, 'directory headers must not be deleted')

select_line 'Other session'
fail_delete = true
press 'd'
press 'd'
select_line 'Other session'
assert(#deletions == 2 and deletions[2] == 'ses_other' and warnings[#warnings]:find('500', 1, true))

select_line 'tests  (1)'
press 'r'
assert(not rename_prompt and #renames == 0, 'directory headers must not open the rename prompt')
select_line 'Other session'
press 'r'
assert(rename_prompt and rename_prompt.default == 'Other session', 'rename must prefill the original title')
assert(#renames == 0, 'canceling rename must not send a request')
rename_input = '   '
press 'r'
assert(#renames == 0, 'a blank title must not be saved')
rename_input = 'Other session'
press 'r'
assert(#renames == 0, 'an unchanged title must not be saved')
rename_input = 'Other session "已重命名"'
fail_rename = true
press 'r'
select_line 'Other session'
assert(#renames == 1 and warnings[#warnings]:find('404', 1, true), 'failed rename must report the HTTP error')
fail_rename = false
local terminal_before_rename = vim.api.nvim_win_get_buf(main)
press 'r'
assert(#renames == 2 and vim.deep_equal(renames[2], { id = 'ses_other', title = rename_input }))
assert(vim.api.nvim_get_current_line():find(rename_input, 1, true), 'rename must update the selected row immediately')
assert(vim.api.nvim_win_get_buf(main) == terminal_before_rename and #terminals == 5, 'rename must not switch terminals')

local restart_map
for _, map in ipairs(vim.api.nvim_buf_get_keymap(other_terminal, 't')) do
  if map.desc == 'Restart workspace' then restart_map = map end
end
assert(restart_map and restart_map.callback, 'terminal input mode must map <leader>R to restart')
restart_map.callback()
assert(not vim.api.nvim_buf_is_valid(other_terminal), 'restarting must release hidden terminals')
print 'opencode-sessions: ok'
