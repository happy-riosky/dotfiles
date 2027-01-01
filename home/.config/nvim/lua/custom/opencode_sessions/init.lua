-- OpenCode 会话模式：左侧会话列表 + 右侧真实 OpenCode TUI。
-- 会话列表与运行状态来自后台服务的 v2 HTTP API；主体是终端里的真实 TUI，
-- 因此流式输出、进度、权限确认和输入都交给 OpenCode 自己处理。

local M = {}

local uv = vim.uv or vim.loop

local defaults = {
  width = 44,
  max_sessions = 5000,
  poll_ms = 2000,
  group_by_directory = false,
  sort_by = 'updated',
  sort_reverse = false,
}

local config = vim.deepcopy(defaults)

local ns = vim.api.nvim_create_namespace('opencode-sessions')

local function notify(msg, level) vim.notify(msg, level or vim.log.levels.INFO) end

local state = {
  initialized = false,
  width = defaults.width,
  tabpage = nil,
  return_tab = nil,
  sidebar_win = nil,
  sidebar_buf = nil,
  main_win = nil,
  sessions = {},
  filtered = {},
  idx = 0,
  query = '',
  current_id = nil,
  pending_delete = nil,
  active = {},
  jobs = {},
  job_parent = {},
  asks = {},
  terminal = nil,
  terminals = {},
  error = nil,
  last_lines = nil,
  rows = {},
  row_lines = {},
  folded = {},
  grouped = false,
  sort_by = 'updated',
  sort_reverse = false,
  timer = nil,
  ticks = 0,
  search = nil,
  help = nil,
  service = nil,
  pinned = {},
}

local function pins_path()
  return vim.fn.stdpath('state') .. '/opencode-sessions-pins.json'
end

local function load_pins()
  local file = io.open(pins_path(), 'r')
  if not file then return end
  local content = file:read '*a'
  file:close()
  local ok, data = pcall(vim.json.decode, content)
  if not ok or type(data) ~= 'table' then return end
  for _, id in ipairs(data) do
    if type(id) == 'string' then state.pinned[id] = true end
  end
end

local function save_pins()
  local ids = {}
  for id in pairs(state.pinned) do
    table.insert(ids, id)
  end
  table.sort(ids)
  local path = pins_path()
  local ok, err = pcall(function()
    vim.fn.mkdir(vim.fn.fnamemodify(path, ':h'), 'p')
    vim.fn.writefile({ vim.json.encode(ids) }, path)
  end)
  if not ok then notify(('Cannot save pins: %s'):format(err), vim.log.levels.ERROR) end
end

local function opencode_exe() return vim.fn.exepath 'opencode' end

local function ensure_service(force)
  if state.service and not force then return state.service end

  local exe = opencode_exe()
  if exe == '' then return nil, 'opencode executable not found' end

  local res = vim.system({ exe, 'service', 'start' }, { text = true, timeout = 5000 }):wait()
  local url = vim.trim(res.stdout or '')
  if res.code ~= 0 or not url:match '^https?://' then
    return nil, 'cannot start opencode service: ' .. (vim.trim(res.stderr or '') ~= '' and vim.trim(res.stderr) or 'unknown error')
  end

  local pw = vim.system({ exe, 'service', 'get', 'password' }, { text = true, timeout = 5000 }):wait()
  local password = vim.trim(pw.stdout or '')
  if pw.code ~= 0 or password == '' then return nil, 'cannot read opencode service password' end

  state.service = {
    url = url,
    auth = 'Basic ' .. vim.base64.encode('opencode:' .. password),
  }
  return state.service
end

local function request(path, query, timeout, method, body)
  local curl = vim.fn.exepath 'curl'
  if curl == '' then return nil, 'curl executable not found' end

  local last_err
  for attempt = 1, method and 1 or 2 do
    local service, err = ensure_service(attempt == 2)
    if not service then return nil, err end

    local args = { curl, '-sS', '--max-time', tostring(timeout or 5), '-H', 'Authorization: ' .. service.auth }
    if method then
      vim.list_extend(args, { '-X', method, '-o', '/dev/null', '-w', '%{http_code}' })
    end
    if body then
      vim.list_extend(args, { '-H', 'Content-Type: application/json', '--data-binary', vim.json.encode(body) })
    end
    if query and next(query) then
      table.insert(args, '-G')
      for k, v in pairs(query) do
        vim.list_extend(args, { '--data-urlencode', k .. '=' .. tostring(v) })
      end
    end
    table.insert(args, service.url .. path)

    local res = vim.system(args, { text = true }):wait()
    if res.code == 0 then
      if method then
        if res.stdout == '204' then return true end
        return nil, 'HTTP ' .. vim.trim(res.stdout or '')
      end
      local ok, data = pcall(vim.json.decode, res.stdout or '')
      if ok and type(data) == 'table' then return data end
      last_err = 'invalid response from opencode service'
    else
      last_err = vim.trim(res.stderr or '') ~= '' and vim.trim(res.stderr) or ('curl exited with ' .. res.code)
    end
  end
  return nil, last_err
end

local function fetch_sessions()
  local sessions, cursor = {}, nil
  while #sessions < config.max_sessions do
    local remaining = math.max(100, config.max_sessions - #sessions)
    local query = { limit = tostring(remaining), order = 'desc', parentID = 'null' }
    if cursor then query.cursor = cursor end
    local data, err = request('/api/session', query, 8)
    if not data then return nil, err end

    local page = data.data or {}
    for _, session in ipairs(page) do
      if #sessions >= config.max_sessions then break end
      if session.parentID == nil and session.id then table.insert(sessions, session) end
    end
    cursor = data.cursor and data.cursor.next or nil
    if not cursor or #page == 0 or #sessions >= config.max_sessions or #page < remaining then break end
  end
  return sessions
end

local function fetch_active()
  local data, err = request('/api/session/active', nil, 3)
  if not data then return nil, err end

  local active = {}
  for id, info in pairs(data.data or {}) do
    if type(info) == 'table' then active[id] = info.type or true else active[id] = true end
  end
  return active
end

local function fetch_jobs()
  local data = request('/api/experimental/job', { status = 'running' }, 3)
  if not data then return nil end

  local jobs, parents, shell_ids = {}, {}, {}
  for _, job in ipairs(data.data or {}) do
    if type(job) == 'table' and job.status == 'running' and job.sessionID then
      local id = job.sessionID
      local entry = jobs[id] or { shells = 0, subagents = 0 }
      if job.kind == 'shell' then
        entry.shells = entry.shells + 1
        jobs[id] = entry
        shell_ids[id] = true
      elseif job.kind == 'subagent' then
        entry.subagents = entry.subagents + 1
        jobs[id] = entry
        local child = job.childSessionID or job.id
        if child and child ~= id then parents[child] = id end
      end
    end
  end

  -- /api/experimental/job is global and can include shells outside a session's current
  -- location; the TUI counts shells from /api/shell for the session location.
  local session_dirs, dirs = {}, {}
  for _, session in ipairs(state.sessions) do
    if session.id and shell_ids[session.id] then
      local dir = (session.location and session.location.directory) or ''
      if dir ~= '' then
        session_dirs[session.id] = dir
        dirs[dir] = true
      end
    end
  end
  local counts = {}
  for dir in pairs(dirs) do
    local shells = request('/api/shell', { ['location[directory]'] = dir }, 3)
    if shells then
      local n = {}
      for _, shell in ipairs(shells.data or {}) do
        if type(shell) == 'table' and shell.status == 'running' then
          local sid = shell.metadata and shell.metadata.sessionID
          if sid then n[sid] = (n[sid] or 0) + 1 end
        end
      end
      counts[dir] = n
    end
  end
  for sid in pairs(shell_ids) do
    local dir = session_dirs[sid]
    local n = dir and counts[dir]
    if n then
      local entry = jobs[sid]
      entry.shells = n[sid] or 0
      if entry.shells == 0 and entry.subagents == 0 then jobs[sid] = nil end
    end
  end
  return jobs, parents
end

local function fetch_asks(active, job_parent)
  local top = {}
  for _, session in ipairs(state.sessions) do
    top[session.id] = true
  end

  local targets = {}
  for id in pairs(active) do
    local target, seen = id, {}
    while not top[target] and job_parent[target] and not seen[target] do
      seen[target] = true
      target = job_parent[target]
    end
    if top[target] then targets[id] = target end
  end

  local asks = {}
  for source, target in pairs(targets) do
    local permission = request('/api/session/' .. source .. '/permission', nil, 3)
    local form = request('/api/session/' .. source .. '/form', nil, 3)
    if not permission and not form then
      if not asks[target] and state.asks[target] then asks[target] = state.asks[target] end
    else
      local entry = asks[target] or { permissions = 0, questions = 0 }
      if permission and type(permission.data) == 'table' then
        entry.permissions = entry.permissions + #permission.data
      end
      if form and type(form.data) == 'table' then
        entry.questions = entry.questions + #form.data
      end
      if entry.permissions > 0 or entry.questions > 0 then asks[target] = entry end
    end
  end
  return asks
end

local function parse_query(q)
  local tokens = {}
  local home = (vim.env.HOME or ''):lower()
  local i, n = 1, #q
  while i <= n do
    while i <= n and q:sub(i, i):match '%s' do i = i + 1 end
    if i > n then break end

    local buf = {}
    while i <= n and not q:sub(i, i):match '%s' do
      if q:sub(i, i) == '"' then
        i = i + 1
        while i <= n and q:sub(i, i) ~= '"' do
          table.insert(buf, q:sub(i, i))
          i = i + 1
        end
        if i <= n then i = i + 1 end
      else
        table.insert(buf, q:sub(i, i))
        i = i + 1
      end
    end

    local token = table.concat(buf):lower()
    if token:sub(1, 4) == 'dir:' then
      local value = token:sub(5)
      if value:sub(1, 2) == '~/' and home ~= '' then value = home .. value:sub(2) end
      if value ~= '' then table.insert(tokens, { dir = true, value = value }) end
    elseif token ~= '' then
      table.insert(tokens, { value = token })
    end
  end
  return tokens
end

local function session_matches(session, tokens)
  local title = tostring(session.title or ''):lower()
  local dir = tostring((session.location or {}).directory or ''):lower()
  local id = tostring(session.id or ''):lower()
  for _, token in ipairs(tokens) do
    if token.dir then
      if not dir:find(token.value, 1, true) then return false end
    elseif not (title:find(token.value, 1, true) or dir:find(token.value, 1, true) or id:find(token.value, 1, true)) then
      return false
    end
  end
  return true
end

local function filter_sessions(query)
  local tokens = parse_query(query)
  local filtered = {}
  for _, session in ipairs(state.sessions) do
    if #tokens == 0 or session_matches(session, tokens) then table.insert(filtered, session) end
  end
  return filtered
end

local function truncate(text, maxw)
  if maxw <= 0 then return '' end
  if vim.fn.strdisplaywidth(text) <= maxw then return text end
  local out, width = '', 0
  for _, ch in ipairs(vim.fn.split(text, '\\zs')) do
    local cw = vim.fn.strdisplaywidth(ch)
    if width + cw > maxw - 1 then break end
    out = out .. ch
    width = width + cw
  end
  return out .. '…'
end

local function display_dir(dir)
  if not dir or dir == '' then return '(no directory)' end
  local home = vim.env.HOME
  if home and home ~= '' then
    if dir == home then return '~' end
    if dir:sub(1, #home + 1) == home .. '/' then return '~' .. dir:sub(#home + 1) end
  end
  return dir
end

local function tail_truncate(text, maxw)
  if maxw <= 0 then return '' end
  if vim.fn.strdisplaywidth(text) <= maxw then return text end
  local out, width = '', 0
  local chars = vim.fn.split(text, '\\zs')
  for i = #chars, 1, -1 do
    local cw = vim.fn.strdisplaywidth(chars[i])
    if width + cw > maxw - 1 then break end
    out = chars[i] .. out
    width = width + cw
  end
  return '…' .. out
end

local function session_dir(session)
  return (session.location and session.location.directory) or ''
end

local function session_status(session)
  local ask = state.asks[session.id]
  if ask and ask.permissions > 0 then return 'permission' end
  if ask and ask.questions > 0 then return 'question' end
  if state.active[session.id] then return 'running' end
  local job = state.jobs[session.id]
  if job and job.subagents > 0 then return 'subagent' end
  if job and job.shells > 0 then return 'shell' end
  if session.outcome == 'failed' then return 'failed' end
  if session.outcome == 'succeeded' then return 'succeeded' end
  if session.outcome == 'interrupted' then return 'interrupted' end
  return 'idle'
end

local function status_icon(status, session)
  local job = state.jobs[session.id]
  if status == 'subagent' then
    local count = job and job.subagents or 1
    return count > 1 and ('↳' .. count) or '↳'
  elseif status == 'shell' then
    local count = job and job.shells or 1
    return count > 1 and ('$' .. count) or '$'
  end
end

local icons = {
  permission = '!',
  question = '?',
  running = '●',
  subagent = '↳',
  shell = '$',
  failed = '✗',
  succeeded = '✓',
  interrupted = '■',
  idle = '○',
}
local icon_hl = {
  permission = 'OcSessionsPermission',
  question = 'OcSessionsQuestion',
  running = 'OcSessionsRunning',
  subagent = 'OcSessionsSubagent',
  shell = 'OcSessionsShell',
  failed = 'OcSessionsFailed',
  succeeded = 'OcSessionsSuccess',
  interrupted = 'OcSessionsInterrupted',
  idle = 'OcSessionsIdle',
}

local function session_badges(session, status)
  local job = state.jobs[session.id]
  if not job then return {} end
  local badges = {}
  if job.shells > 0 and status ~= 'shell' then
    badges[#badges + 1] = {
      text = job.shells > 1 and ('$' .. job.shells) or '$',
      group = 'OcSessionsShell',
    }
  end
  if job.subagents > 0 and status ~= 'subagent' then
    badges[#badges + 1] = {
      text = job.subagents > 1 and ('↳' .. job.subagents) or '↳',
      group = 'OcSessionsSubagent',
    }
  end
  return badges
end

local sort_keys = { 'updated', 'created', 'title', 'directory', 'status' }
local sort_labels = {
  updated = 'recent',
  created = 'created',
  title = 'title',
  directory = 'dir',
  status = 'status',
}

local function session_time(session, field)
  local time = session.time
  if type(time) ~= 'table' then return 0 end
  return tonumber(time[field]) or 0
end

local status_order = {
  permission = 0,
  question = 1,
  running = 2,
  subagent = 3,
  shell = 4,
  failed = 5,
  interrupted = 6,
  succeeded = 7,
  idle = 8,
}

local function status_rank(session)
  return status_order[session_status(session)] or 9
end

local function compare_values(a, b)
  if a < b then return -1 end
  if a > b then return 1 end
  return 0
end

local function compare_sessions(a, b)
  local pa, pb = state.pinned[a.id] == true, state.pinned[b.id] == true
  if pa ~= pb then return pa end

  local key = state.sort_by
  local c = 0
  if key == 'updated' or key == 'created' then
    c = compare_values(session_time(a, key), session_time(b, key))
    if not state.sort_reverse then c = -c end
  elseif key == 'title' then
    c = compare_values(tostring(a.title or ''):lower(), tostring(b.title or ''):lower())
    if state.sort_reverse then c = -c end
  elseif key == 'directory' then
    c = compare_values(session_dir(a):lower(), session_dir(b):lower())
    if state.sort_reverse then c = -c end
  elseif key == 'status' then
    c = compare_values(status_rank(a), status_rank(b))
    if state.sort_reverse then c = -c end
  end
  if c ~= 0 then return c < 0 end

  local ua, ub = session_time(a, 'updated'), session_time(b, 'updated')
  if ua ~= ub then return ua > ub end
  return tostring(a.id or '') < tostring(b.id or '')
end

local function sort_sessions(sessions)
  table.sort(sessions, compare_sessions)
end

local function sort_arrow()
  local default_desc = state.sort_by == 'updated' or state.sort_by == 'created'
  local desc = default_desc ~= state.sort_reverse
  return desc and '↓' or '↑'
end

local function is_folded(dir)
  return state.folded[dir] == true
end

local function build_rows()
  local rows = {}
  if state.grouped then
    local groups, order = {}, {}
    for _, session in ipairs(state.filtered) do
      local dir = session_dir(session)
      if not groups[dir] then
        groups[dir] = {}
        order[#order + 1] = dir
      end
      table.insert(groups[dir], session)
    end
    for _, dir in ipairs(order) do
      local group = groups[dir]
      rows[#rows + 1] = { kind = 'header', dir = dir, count = #group }
      if not is_folded(dir) then
        for _, session in ipairs(group) do
          rows[#rows + 1] = { kind = 'session', session = session, dir = dir }
        end
      end
    end
  else
    for _, session in ipairs(state.filtered) do
      rows[#rows + 1] = { kind = 'session', session = session, dir = session_dir(session) }
    end
  end
  state.rows = rows
end

local help_ns = vim.api.nvim_create_namespace('opencode-sessions-help')

local function define_highlights()
  local groups = {
    OcSessionsHeader = { link = 'Title', default = true },
    OcSessionsGroup = { link = 'Type', default = true },
    OcSessionsCurrent = { link = 'Visual', default = true },
    OcSessionsCurrentMarker = { link = 'Title', default = true },
    OcSessionsPinned = { link = 'Special', default = true },
    OcSessionsDir = { link = 'Comment', default = true },
    OcSessionsHelpSection = { link = 'Title', default = true },
    OcSessionsHelpKey = { link = 'Special', default = true },
    OcSessionsRunning = { link = 'DiagnosticInfo', default = true },
    OcSessionsShell = { link = 'DiagnosticHint', default = true },
    OcSessionsSubagent = { link = 'Special', default = true },
    OcSessionsPermission = { link = 'DiagnosticError', default = true },
    OcSessionsQuestion = { link = 'DiagnosticWarn', default = true },
    OcSessionsFailed = { link = 'DiagnosticError', default = true },
    OcSessionsSuccess = { link = 'DiagnosticOk', default = true },
    OcSessionsInterrupted = { link = 'DiagnosticWarn', default = true },
    OcSessionsIdle = { link = 'Comment', default = true },
    OcSessionsError = { link = 'DiagnosticError', default = true },
    OcSessionsHint = { link = 'Comment', default = true },
  }
  for name, hl in pairs(groups) do
    vim.api.nvim_set_hl(0, name, hl)
  end
  local red = vim.api.nvim_get_hl(0, { name = 'tinted_gui08' }).fg
  if red then
    vim.api.nvim_set_hl(0, 'OcSessionsDeletePrompt', {
      fg = vim.api.nvim_get_hl(0, { name = 'tinted_gui00' }).fg,
      bg = red,
    })
  else
    red = vim.api.nvim_get_hl(0, { name = 'DiagnosticError' }).fg
    vim.api.nvim_set_hl(0, 'OcSessionsDeletePrompt', {
      fg = vim.api.nvim_get_hl(0, { name = 'Normal' }).bg or 'NONE',
      bg = red,
    })
  end
end

local function workspace_valid()
  return state.tabpage ~= nil
    and vim.api.nvim_tabpage_is_valid(state.tabpage)
    and state.sidebar_win ~= nil
    and vim.api.nvim_win_is_valid(state.sidebar_win)
    and state.sidebar_buf ~= nil
    and vim.api.nvim_buf_is_valid(state.sidebar_buf)
    and state.main_win ~= nil
    and vim.api.nvim_win_is_valid(state.main_win)
end

local function sync_pending_delete()
  if not state.pending_delete then return end
  local row = state.rows[state.idx]
  if not row or row.kind ~= 'session' or row.session.id ~= state.pending_delete then state.pending_delete = nil end
end

local function render()
  if not workspace_valid() then return end
  sync_pending_delete()
  local win, buf = state.sidebar_win, state.sidebar_buf
  local width = math.max(10, vim.api.nvim_win_get_width(win))
  local lines, marks = {}, {}
  state.row_lines = {}

  local header = (' Sessions %d/%d  %s%s'):format(
    #state.filtered,
    #state.sessions,
    sort_labels[state.sort_by] or state.sort_by,
    sort_arrow()
  )
  if state.query ~= '' then header = header .. '  /' .. state.query end
  if state.error then header = header .. ' !' end
  table.insert(lines, truncate(header, width - 1))
  marks[#marks + 1] = { row = 0, group = state.error and 'OcSessionsError' or 'OcSessionsHeader' }

  if state.error and #state.sessions == 0 then
    table.insert(lines, '')
    table.insert(lines, truncate('  ' .. state.error, width))
    marks[#marks + 1] = { row = 2, group = 'OcSessionsError' }
  elseif #state.filtered == 0 then
    table.insert(lines, '')
    table.insert(lines, truncate(state.query ~= '' and '  No matching sessions' or '  No sessions yet', width))
    marks[#marks + 1] = { row = 2, group = 'OcSessionsHint' }
  else
    local function add_session(session, row_index, show_dir)
      local status = session_status(session)
      local current = session.id == state.current_id
      local pinned = state.pinned[session.id] == true
      local marker = current and '* ' or '  '
      local pin_marker = pinned and '⚑ ' or '  '
      local title = tostring(session.title or ''):gsub('%s+', ' ')
      if title == '' then title = '(untitled)' end
      local icon = status_icon(status, session) or icons[status] or icons.idle
      local badges = session_badges(session, status)
      local prefix = marker .. pin_marker .. icon .. ' '
      local badge_col, badge_marks = #prefix, {}
      for _, badge in ipairs(badges) do
        badge_marks[#badge_marks + 1] = {
          col = badge_col,
          end_col = badge_col + #badge.text,
          group = badge.group,
        }
        prefix = prefix .. badge.text .. ' '
        badge_col = badge_col + #badge.text + 1
      end

      if state.pending_delete == session.id then
        table.insert(lines, truncate('      Press d again to confirm', width))
        state.row_lines[row_index] = #lines
        marks[#marks + 1] = { row = #lines - 1, group = 'OcSessionsDeletePrompt' }
      else
        table.insert(lines, prefix .. truncate(title, math.max(1, width - vim.fn.strdisplaywidth(prefix))))
        state.row_lines[row_index] = #lines
        local row = #lines - 1
        if current then
          marks[#marks + 1] = { row = row, group = 'OcSessionsCurrent' }
          marks[#marks + 1] = {
            row = row,
            col = 0,
            end_col = #marker - 1,
            group = 'OcSessionsCurrentMarker',
            priority = 250,
          }
        end
        if pinned then
          marks[#marks + 1] = {
            row = row,
            col = #marker,
            end_col = #marker + #'⚑',
            group = 'OcSessionsPinned',
            priority = 300,
          }
        end
        local icon_col = #marker + #pin_marker
        marks[#marks + 1] = {
          row = row,
          col = icon_col,
          end_col = icon_col + #icon,
          group = icon_hl[status] or 'OcSessionsIdle',
          priority = 300,
        }
        for _, badge in ipairs(badge_marks) do
          marks[#marks + 1] = {
            row = row,
            col = badge.col,
            end_col = badge.end_col,
            group = badge.group,
            priority = 300,
          }
        end
      end

      if show_dir then
        local dir_line = '      ' .. tail_truncate(display_dir(session_dir(session)), math.max(1, width - 7))
        table.insert(lines, truncate(dir_line, width))
        marks[#marks + 1] = { row = #lines - 1, group = 'OcSessionsDir' }
      end
    end

    for row_index, row in ipairs(state.rows) do
      if row.kind == 'header' then
        local folded = is_folded(row.dir)
        local suffix = ('  (%d)'):format(row.count)
        local group_width = math.max(1, width - 2 - vim.fn.strdisplaywidth(suffix))
        local arrow = folded and '▸ ' or '▾ '
        local group_line = truncate(arrow .. tail_truncate(display_dir(row.dir), group_width) .. suffix, width)
        table.insert(lines, group_line)
        state.row_lines[row_index] = #lines
        local row = #lines - 1
        local suffix_start = #group_line - #suffix
        if suffix_start >= 0 and group_line:sub(suffix_start + 1) == suffix then
          marks[#marks + 1] = {
            row = row,
            col = 0,
            end_col = suffix_start,
            group = 'OcSessionsGroup',
            priority = 200,
          }
          marks[#marks + 1] = {
            row = row,
            col = suffix_start,
            end_col = #group_line,
            group = 'OcSessionsDir',
            priority = 200,
          }
        else
          marks[#marks + 1] = {
            row = row,
            col = 0,
            end_col = #group_line,
            group = 'OcSessionsGroup',
            priority = 200,
          }
        end
      else
        add_session(row.session, row_index, not state.grouped)
      end
    end
  end

  if not vim.deep_equal(lines, state.last_lines) then
    state.last_lines = lines
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for _, mark in ipairs(marks) do
      if mark.col then
        vim.api.nvim_buf_set_extmark(buf, ns, mark.row, mark.col, {
          end_col = mark.end_col,
          hl_group = mark.group,
          priority = mark.priority or 200,
        })
      else
        vim.api.nvim_buf_set_extmark(buf, ns, mark.row, 0, {
          line_hl_group = mark.group,
          priority = mark.priority or 100,
        })
      end
    end
  end

  local line = state.row_lines[state.idx] or 1
  pcall(vim.api.nvim_win_set_cursor, win, { math.min(line, #lines), 0 })
end

local function sync_index_from_cursor()
  if not workspace_valid() then return end
  if vim.api.nvim_get_current_win() ~= state.sidebar_win then return end
  local line = vim.api.nvim_win_get_cursor(state.sidebar_win)[1]
  local best_idx, best_line
  for i, row_line in ipairs(state.row_lines) do
    if row_line <= line and (not best_line or row_line > best_line) then
      best_idx, best_line = i, row_line
    end
  end
  if best_idx and best_idx ~= state.idx then
    state.idx = best_idx
    sync_pending_delete()
  elseif not best_idx then
    state.pending_delete = nil
  end
end

local function current_row()
  sync_index_from_cursor()
  return state.rows[state.idx]
end

local function apply_filter(refreshing, keep_position)
  local prev = current_row()
  if keep_position then prev = nil end
  local prev_id = prev and prev.kind == 'session' and prev.session.id or nil
  local prev_dir = prev and prev.dir or nil
  local prev_kind = prev and prev.kind or nil
  local old_idx = state.idx

  local filtered = filter_sessions(state.query)
  sort_sessions(filtered)
  state.filtered = filtered
  build_rows()

  local rows = state.rows
  if #rows == 0 then
    state.idx = 0
  else
    local found
    if prev_id then
      for i, row in ipairs(rows) do
        if row.kind == 'session' and row.session.id == prev_id then
          found = i
          break
        end
      end
    end
    if not found and prev_dir then
      if prev_kind == 'header' then
        for i, row in ipairs(rows) do
          if row.kind == 'header' and row.dir == prev_dir then
            found = i
            break
          end
        end
      end
      if not found then
        for i, row in ipairs(rows) do
          if row.kind == 'session' and row.dir == prev_dir then
            found = i
            break
          end
        end
      end
    end

    if found then
      state.idx = found
    elseif refreshing and old_idx > 0 then
      state.idx = math.min(old_idx, #rows)
    else
      state.idx = 1
    end
  end
  render()
end

local function rebuild_preserving(prev)
  local prev_id = prev and prev.kind == 'session' and prev.session.id or nil
  local prev_dir = prev and prev.dir or nil
  build_rows()

  local rows = state.rows
  if #rows == 0 then
    state.idx = 0
  else
    local found
    if prev_id then
      for i, row in ipairs(rows) do
        if row.kind == 'session' and row.session.id == prev_id then
          found = i
          break
        end
      end
    end
    if not found and prev_dir then
      for i, row in ipairs(rows) do
        if row.kind == 'header' and row.dir == prev_dir then
          found = i
          break
        end
      end
    end
    if not found and prev_dir then
      for i, row in ipairs(rows) do
        if row.kind == 'session' and row.dir == prev_dir then
          found = i
          break
        end
      end
    end
    state.idx = found or math.max(1, math.min(state.idx, #rows))
  end
  render()
end

local function set_query(query)
  if state.query == query then return end
  state.query = query
  if query ~= '' then state.folded = {} end
  apply_filter(false)
end

local function toggle_grouping()
  state.grouped = not state.grouped
  apply_filter(true)
end

local function toggle_fold_current()
  if not state.grouped then return end
  local row = current_row()
  if not row then return end
  if is_folded(row.dir) then
    state.folded[row.dir] = nil
  else
    state.folded[row.dir] = true
  end
  rebuild_preserving(row)
end

local function open_fold_current()
  if not state.grouped then return end
  local row = current_row()
  if not row or not is_folded(row.dir) then return end
  state.folded[row.dir] = nil
  rebuild_preserving(row)
end

local function close_fold_current()
  if not state.grouped then return end
  local row = current_row()
  if not row or is_folded(row.dir) then return end
  state.folded[row.dir] = true
  rebuild_preserving(row)
end

local function fold_all()
  if not state.grouped then return end
  local prev = current_row()
  state.folded = {}
  for _, session in ipairs(state.filtered) do
    state.folded[session_dir(session)] = true
  end
  rebuild_preserving(prev)
end

local function unfold_all()
  local prev = current_row()
  state.folded = {}
  rebuild_preserving(prev)
end

local function cycle_sort()
  local index = 1
  for i, key in ipairs(sort_keys) do
    if key == state.sort_by then
      index = i
      break
    end
  end
  state.sort_by = sort_keys[index % #sort_keys + 1]
  state.sort_reverse = false
  apply_filter(true)
  if #state.rows > 0 then state.idx = 1 end
  render()
  notify(('Sort: %s %s'):format(sort_labels[state.sort_by] or state.sort_by, sort_arrow()))
end

local function reverse_sort()
  state.sort_reverse = not state.sort_reverse
  apply_filter(true)
  if #state.rows > 0 then state.idx = 1 end
  render()
  notify(('Sort: %s %s'):format(sort_labels[state.sort_by] or state.sort_by, sort_arrow()))
end

local function filter_current_dir()
  local row = current_row()
  if not row then return end
  if not row.dir or row.dir == '' then
    notify('No directory for selected item', vim.log.levels.WARN)
    return
  end
  local shown = display_dir(row.dir):lower()
  if shown:find '%s' then shown = '"' .. shown .. '"' end
  state.query = 'dir:' .. shown
  state.folded = {}
  apply_filter(false)
end

local function toggle_pin_current()
  local row = current_row()
  if not row or row.kind ~= 'session' then
    notify('Select a session to pin', vim.log.levels.WARN)
    return
  end
  local id = row.session.id
  local pinned = not state.pinned[id]
  state.pinned[id] = pinned and true or nil
  save_pins()
  apply_filter(true, not pinned)
  notify(pinned and 'Pin session' or 'Unpin session')
end

local function yank_text(text, label)
  if not text or text == '' then return end
  local ok = pcall(vim.fn.setreg, '+', text)
  if not ok then pcall(vim.fn.setreg, '"', text) end
  notify(('Copied %s: %s'):format(label, text))
end

local function yank_current()
  local row = current_row()
  if not row then return end
  if row.kind == 'header' then
    yank_text(row.dir, 'directory')
  else
    yank_text(row.session.id, 'session id')
  end
end

local function yank_current_dir()
  local row = current_row()
  if row then yank_text(row.dir, 'directory') end
end

local function open_lazygit_current()
  local row = current_row()
  local dir = row and row.dir
  if not dir or dir == '' or vim.fn.isdirectory(dir) ~= 1 then
    notify('No valid directory for selected item', vim.log.levels.WARN)
    return
  end
  vim.w.lazygit_cwd = dir
  local ok, err = pcall(vim.cmd, 'LazyGit')
  vim.w.lazygit_cwd = nil
  if not ok then notify('Cannot open lazygit: ' .. tostring(err), vim.log.levels.ERROR) end
end

local function move(delta)
  local count = #state.rows
  if count == 0 then return end
  local idx = state.idx == 0 and 1 or state.idx + delta
  idx = math.max(1, math.min(count, idx))
  if idx ~= state.idx then
    state.idx = idx
    render()
  end
end

local function goto_index(idx)
  if #state.rows == 0 then return end
  idx = math.max(1, math.min(#state.rows, idx))
  if idx ~= state.idx then
    state.idx = idx
    render()
  end
end

local function page_move(fraction)
  local height = workspace_valid() and vim.api.nvim_win_get_height(state.sidebar_win) or 10
  local delta = math.max(1, math.floor(height * math.abs(fraction)))
  move(fraction < 0 and -delta or delta)
end

local function jump_group(delta)
  local i = state.idx
  while true do
    i = i + delta
    if i < 1 or i > #state.rows then return end
    if state.rows[i].kind == 'header' then
      state.idx = i
      render()
      return
    end
  end
end

local function close_search(focus_sidebar)
  local search = state.search
  if not search then return end
  state.search = nil
  if search.aug then pcall(vim.api.nvim_del_augroup_by_id, search.aug) end
  if search.win and vim.api.nvim_win_is_valid(search.win) then pcall(vim.api.nvim_win_close, search.win, true) end
  if focus_sidebar and state.sidebar_win and vim.api.nvim_win_is_valid(state.sidebar_win) then
    vim.api.nvim_set_current_win(state.sidebar_win)
    vim.cmd 'stopinsert'
  end
end

local function open_search()
  if not workspace_valid() then return end
  if state.search and state.search.win and vim.api.nvim_win_is_valid(state.search.win) then
    vim.api.nvim_set_current_win(state.search.win)
    vim.cmd 'startinsert!'
    return
  end

  local sbuf = vim.api.nvim_create_buf(false, true)
  vim.bo[sbuf].buftype = 'nofile'
  vim.bo[sbuf].bufhidden = 'wipe'
  vim.bo[sbuf].swapfile = false
  vim.bo[sbuf].filetype = 'opencode-sessions-filter'
  vim.api.nvim_buf_set_lines(sbuf, 0, -1, false, { state.query })

  local sw = math.max(10, vim.api.nvim_win_get_width(state.sidebar_win) - 2)
  local win = vim.api.nvim_open_win(sbuf, true, {
    relative = 'win',
    win = state.sidebar_win,
    row = 0,
    col = 0,
    width = sw,
    height = 1,
    style = 'minimal',
    border = 'rounded',
    title = ' Filter ',
    title_pos = 'center',
  })
  vim.wo[win].wrap = false
  vim.wo[win].cursorline = false
  state.search = { win = win, buf = sbuf, prev_query = state.query }

  local aug = vim.api.nvim_create_augroup('opencode-sessions-filter', { clear = true })
  state.search.aug = aug
  local function sync()
    if not vim.api.nvim_buf_is_valid(sbuf) then return end
    set_query(vim.api.nvim_buf_get_lines(sbuf, 0, 1, false)[1] or '')
  end
  vim.api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI', 'TextChangedP' }, { group = aug, buffer = sbuf, callback = sync })
  local function accept()
    sync()
    close_search(true)
  end
  local function cancel()
    local previous = state.search and state.search.prev_query or ''
    close_search(true)
    if vim.v.hlsearch == 1 then pcall(vim.cmd, 'nohlsearch') end
    if state.query ~= previous then
      state.query = previous
      apply_filter(false)
    end
  end
  vim.keymap.set({ 'i', 'n' }, '<Esc>', cancel, { buffer = sbuf, nowait = true, silent = true })
  vim.keymap.set({ 'i', 'n' }, '<C-c>', cancel, { buffer = sbuf, nowait = true, silent = true })
  vim.keymap.set({ 'i', 'n' }, '<CR>', accept, { buffer = sbuf, nowait = true, silent = true })

  vim.api.nvim_win_set_cursor(win, { 1, #state.query })
  vim.cmd 'startinsert!'
end

local help_lines = {
  ' Navigation',
  '   j / k, ↓ / ↑      Move selection',
  '   gg / G             First / last',
  '   Ctrl-d / Ctrl-u    Half page down / up',
  '   PgDn / PgUp        Full page down / up',
  '   [ / ]              Previous / next directory group',
  '',
  ' Sessions & groups',
  '   Enter              Toggle group / switch session',
  '   i                  Focus selected session input',
  '   n                  Open start screen in selected directory',
  '   r                  Rename selected session',
  '   dd                 Delete selected session (Esc cancels)',
  '   za / zo / zc       Toggle / open / close group fold',
  '   zM / zR            Fold / unfold all groups',
  '   t                  Toggle group by directory',
  '   p                  Pin / unpin session',
  '',
  ' Status icons',
  '   ! / ?              Permission / question pending',
  '   ●                  Running',
  '   ↳N / $N            Subagent / shell running',
  '   ✗ / ■ / ✓ / ○      Failed / interrupted / succeeded / idle',
  '',
  ' Search, sort & misc',
  '   /                  Filter title / dir / id (dir:...)',
  '   f                  Filter by current directory',
  '   Esc                Cancel search / delete / clear filter',
  '   s / S              Cycle sort field / reverse direction',
  '   R                  Refresh now',
  '   <leader>R          Restart workspace',
  '   <leader>gg         Open lazygit in selected directory',
  '   y / Y              Copy session id / directory',
  '   < / >              Narrow / widen sidebar',
  '   q                  Leave workspace',
  '   ?                  Toggle this help',
}

local function close_help(focus_sidebar)
  local help = state.help
  if not help then return end
  state.help = nil
  if help.win and vim.api.nvim_win_is_valid(help.win) then pcall(vim.api.nvim_win_close, help.win, true) end
  if focus_sidebar and state.sidebar_win and vim.api.nvim_win_is_valid(state.sidebar_win) then
    vim.schedule(function()
      if state.sidebar_win and vim.api.nvim_win_is_valid(state.sidebar_win) then
        vim.api.nvim_set_current_win(state.sidebar_win)
      end
    end)
  end
end

local function show_help()
  if state.help and state.help.win and vim.api.nvim_win_is_valid(state.help.win) then
    close_help(true)
    return
  end

  local hbuf = vim.api.nvim_create_buf(false, true)
  vim.bo[hbuf].buftype = 'nofile'
  vim.bo[hbuf].bufhidden = 'wipe'
  vim.bo[hbuf].swapfile = false
  vim.bo[hbuf].filetype = 'opencode-sessions-help'
  vim.api.nvim_buf_set_lines(hbuf, 0, -1, false, help_lines)
  vim.bo[hbuf].modifiable = false
  for i, line in ipairs(help_lines) do
    if line:match '^%s%S' then
      vim.api.nvim_buf_add_highlight(hbuf, help_ns, 'OcSessionsHelpSection', i - 1, 0, -1)
    else
      local indent, key = line:match '^(%s%s%s+)(.-)%s%s+'
      if indent and key and key ~= '' then
        vim.api.nvim_buf_add_highlight(hbuf, help_ns, 'OcSessionsHelpKey', i - 1, #indent, #indent + #key)
      end
    end
  end

  local maxw = 0
  for _, line in ipairs(help_lines) do
    maxw = math.max(maxw, vim.fn.strdisplaywidth(line))
  end
  local width = math.min(maxw + 2, math.max(20, vim.o.columns - 4))
  local height = math.min(#help_lines, math.max(1, vim.o.lines - 4))
  local win = vim.api.nvim_open_win(hbuf, true, {
    relative = 'editor',
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
    style = 'minimal',
    border = 'rounded',
    title = ' OpenCode Sessions Help ',
    title_pos = 'center',
  })
  vim.wo[win].wrap = false
  vim.wo[win].cursorline = false
  state.help = { win = win, buf = hbuf }

  local function close()
    close_help(true)
  end
  for _, lhs in ipairs { 'q', '<Esc>', '<CR>', '?' } do
    vim.keymap.set('n', lhs, close, { buffer = hbuf, nowait = true, silent = true })
  end
end

local manual_refresh
local restart_workspace

local function start_terminal(dir, session_id)
  local exe = opencode_exe()
  if exe == '' then
    notify('opencode executable not found', vim.log.levels.ERROR)
    return false
  end

  -- 空 Lua 表传给 termopen 会被当成列表而不是字典，因此始终设置 cwd。
  local cwd = (dir and dir ~= '' and vim.fn.isdirectory(dir) == 1) and dir or vim.fn.getcwd()
  local opts = {
    cwd = cwd,
    -- OpenTUI's fallback width mode can leave stale foreground colors in the inner terminal.
    env = { OPENTUI_FORCE_UNICODE = '1' },
  }

  local args = { exe }
  if session_id then vim.list_extend(args, { '--session', session_id }) end
  local buf = vim.api.nvim_create_buf(true, false)
  local ok, job = pcall(vim.api.nvim_buf_call, buf, function() return vim.fn.termopen(args, opts) end)
  if not ok or not job or job <= 0 then
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
    notify('failed to start opencode terminal: ' .. tostring(job), vim.log.levels.ERROR)
    return false
  end

  -- Keep the TUI process alive while hidden so it retains unsent input.
  vim.bo[buf].bufhidden = session_id and 'hide' or 'wipe'
  local terminal = { buf = buf, exited = false }
  vim.api.nvim_create_autocmd('TermClose', {
    buffer = buf,
    once = true,
    callback = function() terminal.exited = true end,
  })
  for _, lhs in ipairs { 'R', '<S-R>' } do
    vim.keymap.set('n', lhs, function() manual_refresh() end, { buffer = buf, silent = true, desc = 'Refresh sessions' })
  end
  -- 终端输入模式也会拦截 <leader>R，否则按键会被 OpenCode TUI 当成文本输入。
  -- 部分终端（如 kitty）会把 Shift+r 报成独立的 <S-R>，两种写法都要映射。
  for _, lhs in ipairs { '<leader>R', '<leader><S-R>' } do
    vim.keymap.set({ 'n', 't' }, lhs, function() restart_workspace() end, {
      buffer = buf,
      silent = true,
      nowait = true,
      desc = 'Restart workspace',
    })
  end
  local chan = vim.bo[buf].channel
  local function send(bytes)
    if state.terminal ~= terminal or terminal.exited then return end
    pcall(vim.api.nvim_chan_send, chan, bytes)
  end
  -- 全局 <Esc><Esc> 会等待 timeoutlen 并吞掉单次 Esc；OpenCode 需要单按 Esc 立即中断。
  vim.keymap.set('t', '<Esc>', function() send('\x1b') end, {
    buffer = buf,
    nowait = true,
    silent = true,
    desc = 'Send Esc to opencode',
  })
  -- nvim 终端会把 <S-CR> 归一成 CR，OpenCode 无法区分；直接发送 modifyOtherKeys 序列。
  vim.keymap.set('t', '<S-CR>', function() send('\x1b[27;2;13~') end, {
    buffer = buf,
    nowait = true,
    silent = true,
    desc = 'Insert newline in opencode',
  })
  return terminal
end

local function focus_input()
  if not workspace_valid() then return end
  vim.api.nvim_set_current_win(state.main_win)
  vim.cmd 'startinsert'
end

local function terminal_running(terminal)
  return terminal and vim.api.nvim_buf_is_valid(terminal.buf) and not terminal.exited
end

local function close_terminal(terminal)
  if terminal and vim.api.nvim_buf_is_valid(terminal.buf) then
    pcall(vim.api.nvim_buf_delete, terminal.buf, { force = true })
  end
end

local function show_terminal(terminal, session_id)
  state.terminal = terminal
  state.current_id = session_id
  vim.api.nvim_win_set_buf(state.main_win, terminal.buf)
  render()
end

local function activate(session, enter_input)
  if not session or not workspace_valid() then return end
  local terminal = state.terminals[session.id]
  if not terminal_running(terminal) then
    local replacement = start_terminal(session_dir(session), session.id)
    if not replacement then return end
    state.terminals[session.id] = replacement
    show_terminal(replacement, session.id)
    close_terminal(terminal)
  else
    show_terminal(terminal, session.id)
  end
  if enter_input then focus_input() end
end

local function open_start_screen()
  local row = current_row()
  local dir = row and row.dir
  if not dir or dir == '' or vim.fn.isdirectory(dir) ~= 1 then
    notify('No valid directory for selected item', vim.log.levels.WARN)
    return
  end
  local terminal = start_terminal(dir)
  if not terminal then return end
  show_terminal(terminal)
  focus_input()
end

local function delete_selected_session()
  local row = current_row()
  if not row or row.kind ~= 'session' then
    state.pending_delete = nil
    return
  end

  local id = row.session.id
  if state.pending_delete ~= id then
    state.pending_delete = id
    render()
    return
  end

  state.pending_delete = nil
  local ok, err = request('/api/session/' .. vim.uri_encode(id), nil, 8, 'DELETE')
  if not ok then
    notify('Cannot delete session: ' .. err, vim.log.levels.ERROR)
    render()
    return
  end

  if state.current_id == id then
    state.current_id = nil
    state.terminal = nil
    vim.api.nvim_win_set_buf(state.main_win, vim.api.nvim_create_buf(false, true))
  end
  close_terminal(state.terminals[id])
  state.terminals[id] = nil
  if state.pinned[id] then
    state.pinned[id] = nil
    save_pins()
  end
  state.sessions = vim.tbl_filter(function(session) return session.id ~= id end, state.sessions)
  apply_filter(true)
end

local function activate_highlighted(enter_input)
  local row = current_row()
  if not row then
    if enter_input and state.current_id then
      for _, candidate in ipairs(state.sessions) do
        if candidate.id == state.current_id then
          activate(candidate, true)
          return
        end
      end
    end
    return
  end

  if row.kind == 'header' then
    if not enter_input then
      toggle_fold_current()
      return
    end
    local header_idx = state.idx
    if is_folded(row.dir) then
      state.folded[row.dir] = nil
      build_rows()
      header_idx = nil
      for i, candidate in ipairs(state.rows) do
        if candidate.kind == 'header' and candidate.dir == row.dir then
          header_idx = i
          break
        end
      end
      if not header_idx then
        state.idx = 1
        render()
        return
      end
      state.idx = header_idx
      render()
    end
    local next_row = state.rows[header_idx + 1]
    if next_row and next_row.kind == 'session' and next_row.dir == row.dir then
      state.idx = header_idx + 1
      render()
      activate(next_row.session, true)
    end
    return
  end

  activate(row.session, enter_input)
end

local function refresh_status(force)
  if not workspace_valid() then return end
  local active = fetch_active()
  if not active then return end
  local jobs, parents = fetch_jobs()
  if not jobs then
    jobs, parents = state.jobs, state.job_parent
  end
  local asks = fetch_asks(active, parents)
  if force
    or not vim.deep_equal(state.active, active)
    or not vim.deep_equal(state.jobs, jobs)
    or not vim.deep_equal(state.asks, asks)
  then
    state.active = active
    state.jobs = jobs
    state.job_parent = parents
    state.asks = asks
    if state.sort_by == 'status' then
      apply_filter(true)
    else
      render()
    end
  end
end

local function refresh_sessions(auto_activate)
  local sessions, err = fetch_sessions()
  if not sessions then
    if state.error ~= err then
      state.error = err
      render()
    end
    return
  end
  state.error = nil
  state.sessions = sessions
  apply_filter(true)
  if auto_activate and not state.current_id and not terminal_running(state.terminal) and #state.filtered > 0 then
    for i, row in ipairs(state.rows) do
      if row.kind == 'session' then
        state.idx = i
        break
      end
    end
    activate(state.filtered[1], false)
  end
end

local function rename_selected_session()
  local row = current_row()
  if not row or row.kind ~= 'session' then return end

  if state.pending_delete then
    state.pending_delete = nil
    render()
  end
  local id, original = row.session.id, row.session.title or ''
  local buf = state.sidebar_buf
  vim.ui.input({ prompt = 'Rename session: ', default = original }, function(title)
    if not title or title == original or vim.trim(title) == '' then return end
    if not workspace_valid() or state.sidebar_buf ~= buf then return end

    local ok, err = request('/api/session/' .. vim.uri_encode(id), nil, 8, 'PATCH', { title = title })
    if not ok then
      notify('Cannot rename session: ' .. err, vim.log.levels.ERROR)
      return
    end
    refresh_sessions(false)
  end)
end

manual_refresh = function()
  refresh_sessions(true)
  refresh_status(true)
  if state.error then
    notify(('Refresh failed: %s'):format(state.error), vim.log.levels.ERROR)
  else
    notify(('Sessions refreshed (%d)'):format(#state.sessions))
  end
end

local function stop_timer()
  if not state.timer then return end
  local timer = state.timer
  state.timer = nil
  pcall(timer.stop, timer)
  if not timer:is_closing() then pcall(timer.close, timer) end
end

local function start_timer()
  stop_timer()
  if not config.poll_ms or config.poll_ms <= 0 then return end
  local timer = uv.new_timer()
  state.timer = timer
  state.ticks = 0
  timer:start(
    config.poll_ms,
    config.poll_ms,
    vim.schedule_wrap(function()
      if not workspace_valid() then
        stop_timer()
        return
      end
      state.ticks = state.ticks + 1
      if state.ticks % 15 == 0 then
        refresh_sessions(false)
        refresh_status(false)
      elseif state.ticks % 5 == 0 then
        refresh_status(false)
      end
    end)
  )
end

local function set_sidebar_width(width)
  if not workspace_valid() then return end
  local maxw = math.max(24, math.floor(vim.o.columns * 0.6))
  width = math.max(24, math.min(width, maxw))
  state.width = width
  vim.api.nvim_win_set_width(state.sidebar_win, width)
  render()
end

local function adjust_width(delta) set_sidebar_width(state.width + delta) end

local function setup_sidebar_keymaps(buf)
  local function map(lhs, fn, desc)
    vim.keymap.set('n', lhs, fn, { buffer = buf, silent = true, nowait = true, desc = desc })
  end
  map('j', function() move(1) end, 'Next row')
  map('k', function() move(-1) end, 'Previous row')
  map('<Down>', function() move(1) end, 'Next row')
  map('<Up>', function() move(-1) end, 'Previous row')
  map('gg', function() goto_index(1) end, 'First row')
  map('G', function() goto_index(#state.rows) end, 'Last row')
  map('<C-d>', function() page_move(0.5) end, 'Half page down')
  map('<C-u>', function() page_move(-0.5) end, 'Half page up')
  map('<PageDown>', function() page_move(1) end, 'Page down')
  map('<PageUp>', function() page_move(-1) end, 'Page up')
  map(']', function() jump_group(1) end, 'Next directory group')
  map('[', function() jump_group(-1) end, 'Previous directory group')
  map('<CR>', function() activate_highlighted(false) end, 'Toggle group / switch session')
  map('i', function() activate_highlighted(true) end, 'Focus session input')
  map('n', open_start_screen, 'Open start screen in selected directory')
  map('d', delete_selected_session, 'Delete selected session (press d twice, Esc cancels)')
  map('/', function() open_search() end, 'Filter sessions')
  map('f', function() filter_current_dir() end, 'Filter by current directory')
  map('<Esc>', function()
    local had_pending = state.pending_delete ~= nil
    state.pending_delete = nil
    if vim.v.hlsearch == 1 then pcall(vim.cmd, 'nohlsearch') end
    if state.query ~= '' then
      state.query = ''
      apply_filter(false)
    elseif had_pending then
      render()
    end
  end, 'Cancel search / delete / clear filter')
  map('r', rename_selected_session, 'Rename selected session')
  map('R', manual_refresh, 'Refresh sessions')
  map('<S-R>', manual_refresh, 'Refresh sessions')
  map('<leader>R', function() restart_workspace() end, 'Restart workspace')
  map('<leader><S-R>', function() restart_workspace() end, 'Restart workspace')
  map('t', function() toggle_grouping() end, 'Toggle group by directory')
  map('p', function() toggle_pin_current() end, 'Pin or unpin session')
  map('s', function() cycle_sort() end, 'Cycle sort field')
  map('S', function() reverse_sort() end, 'Reverse sort direction')
  map('za', function() toggle_fold_current() end, 'Toggle group fold')
  map('zo', function() open_fold_current() end, 'Open group fold')
  map('zc', function() close_fold_current() end, 'Close group fold')
  map('zM', function() fold_all() end, 'Fold all groups')
  map('zR', function() unfold_all() end, 'Unfold all groups')
  map('<leader>gg', open_lazygit_current, 'Open lazygit in selected directory')
  map('y', function() yank_current() end, 'Copy session id or directory')
  map('Y', function() yank_current_dir() end, 'Copy directory')
  map('?', function() show_help() end, 'Show help')
  map('q', function() M.toggle() end, 'Leave session workspace')
  map('<', function() adjust_width(-2) end, 'Narrow sidebar')
  map('>', function() adjust_width(2) end, 'Widen sidebar')
  vim.api.nvim_create_autocmd('CursorMoved', {
    buffer = buf,
    callback = function()
      local pending = state.pending_delete
      sync_index_from_cursor()
      if pending and not state.pending_delete then render() end
    end,
  })
  vim.api.nvim_create_autocmd('BufLeave', {
    buffer = buf,
    callback = function()
      if not state.pending_delete then return end
      state.pending_delete = nil
      render()
    end,
  })
end

local function cleanup_workspace()
  stop_timer()
  close_search(false)
  close_help(false)
  close_terminal(state.terminal)
  for _, terminal in pairs(state.terminals) do
    close_terminal(terminal)
  end
  state.terminals = {}
  state.tabpage = nil
  state.return_tab = nil
  state.sidebar_win = nil
  state.sidebar_buf = nil
  state.main_win = nil
  state.current_id = nil
  state.pending_delete = nil
  state.terminal = nil
  state.sessions = {}
  state.filtered = {}
  state.rows = {}
  state.row_lines = {}
  state.folded = {}
  state.idx = 0
  state.query = ''
  state.active = {}
  state.jobs = {}
  state.job_parent = {}
  state.asks = {}
  state.error = nil
  state.last_lines = nil
  state.ticks = 0
end

restart_workspace = function()
  if not workspace_valid() then
    M.open()
    return
  end
  local saved_return_tab = state.return_tab
  local tab = state.tabpage
  stop_timer()
  close_search(false)
  close_help(false)
  if vim.api.nvim_get_current_tabpage() ~= tab then vim.api.nvim_set_current_tabpage(tab) end
  local wins = vim.api.nvim_tabpage_list_wins(tab)
  local keep = state.main_win
  if not (keep and vim.api.nvim_win_is_valid(keep)) then keep = wins[1] end
  for _, win in ipairs(wins) do
    if win ~= keep and vim.api.nvim_win_is_valid(win) then pcall(vim.api.nvim_win_close, win, true) end
  end
  cleanup_workspace()
  if keep and vim.api.nvim_win_is_valid(keep) then
    vim.api.nvim_set_current_win(keep)
    vim.cmd 'enew'
  end
  local loaded = package.loaded['custom.opencode_sessions']
  if loaded then
    package.loaded['custom.opencode_sessions'] = nil
    local ok, fresh = pcall(require, 'custom.opencode_sessions')
    if ok and type(fresh) == 'table' then
      fresh.setup(vim.deepcopy(config))
      fresh.open()
      fresh.set_return_tab(saved_return_tab)
      return
    end
    package.loaded['custom.opencode_sessions'] = loaded
    notify('Cannot reload workspace: ' .. tostring(fresh), vim.log.levels.ERROR)
  end
  M.open()
  if saved_return_tab and vim.api.nvim_tabpage_is_valid(saved_return_tab) and saved_return_tab ~= state.tabpage then
    state.return_tab = saved_return_tab
  end
end

local function ensure_init()
  if state.initialized then return end
  state.initialized = true
  load_pins()
  define_highlights()

  local group = vim.api.nvim_create_augroup('opencode-sessions', { clear = true })
  vim.api.nvim_create_autocmd('TabClosed', {
    group = group,
    callback = function()
      vim.schedule(function()
        if state.tabpage and not vim.api.nvim_tabpage_is_valid(state.tabpage) then cleanup_workspace() end
      end)
    end,
  })
  vim.api.nvim_create_autocmd({ 'ColorScheme', 'FocusGained' }, {
    group = group,
    callback = define_highlights,
  })
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    callback = function() stop_timer() end,
  })
  vim.api.nvim_create_user_command('OpenCodeSessions', function() M.open() end, { desc = 'Open OpenCode session workspace' })
end

function M.setup(opts)
  config = vim.tbl_deep_extend('force', vim.deepcopy(defaults), opts or {})
  if not sort_labels[config.sort_by] then config.sort_by = defaults.sort_by end
  state.width = config.width
  state.grouped = config.group_by_directory == true
  state.sort_by = config.sort_by
  state.sort_reverse = config.sort_reverse == true
  ensure_init()
end

function M.open()
  ensure_init()
  if state.tabpage and vim.api.nvim_tabpage_is_valid(state.tabpage) then
    local current = vim.api.nvim_get_current_tabpage()
    if current ~= state.tabpage then
      state.return_tab = current
      vim.api.nvim_set_current_tabpage(state.tabpage)
    end
    if state.sidebar_win and vim.api.nvim_win_is_valid(state.sidebar_win) then vim.api.nvim_set_current_win(state.sidebar_win) end
    return
  end

  local origin_tab = vim.api.nvim_get_current_tabpage()
  local origin_win = vim.api.nvim_get_current_win()
  local origin_buf = vim.api.nvim_win_get_buf(origin_win)
  local reuse = #vim.api.nvim_tabpage_list_wins(origin_tab) == 1
    and not vim.bo[origin_buf].modified
    and vim.api.nvim_buf_get_name(origin_buf) == ''
    and vim.bo[origin_buf].buftype == ''
  if reuse then
    state.return_tab = nil
  else
    vim.cmd 'tabnew'
    state.return_tab = origin_tab
  end

  local main_win = vim.api.nvim_get_current_win()
  local sbuf = vim.api.nvim_create_buf(false, true)
  vim.bo[sbuf].buftype = 'nofile'
  vim.bo[sbuf].bufhidden = 'wipe'
  vim.bo[sbuf].swapfile = false
  vim.bo[sbuf].filetype = 'opencode-sessions'
  vim.bo[sbuf].modifiable = false

  vim.cmd 'topleft vsplit'
  local sidebar_win = vim.api.nvim_get_current_win()
  state.tabpage = vim.api.nvim_get_current_tabpage()
  state.main_win = main_win
  state.sidebar_win = sidebar_win
  state.sidebar_buf = sbuf
  state.sessions = {}
  state.filtered = {}
  state.rows = {}
  state.row_lines = {}
  state.folded = {}
  state.idx = 0
  state.query = ''
  state.current_id = nil
  state.terminal = nil
  state.active = {}
  state.jobs = {}
  state.job_parent = {}
  state.asks = {}
  state.error = nil
  state.last_lines = nil

  local width = math.max(24, math.min(state.width, math.max(24, vim.o.columns - 30)))
  state.width = width
  vim.api.nvim_win_set_buf(sidebar_win, sbuf)
  vim.api.nvim_win_set_width(sidebar_win, width)
  vim.wo[sidebar_win].number = false
  vim.wo[sidebar_win].relativenumber = false
  vim.wo[sidebar_win].signcolumn = 'no'
  vim.wo[sidebar_win].foldcolumn = '0'
  vim.wo[sidebar_win].wrap = false
  vim.wo[sidebar_win].list = false
  vim.wo[sidebar_win].spell = false
  vim.wo[sidebar_win].cursorline = true
  vim.wo[sidebar_win].winfixwidth = true
  vim.wo[sidebar_win].winfixbuf = true
  vim.wo[main_win].number = false
  vim.wo[main_win].relativenumber = false
  vim.wo[main_win].signcolumn = 'no'
  vim.wo[main_win].foldcolumn = '0'
  vim.wo[main_win].wrap = false
  vim.wo[main_win].list = false
  vim.wo[main_win].spell = false
  vim.wo[main_win].cursorline = false

  setup_sidebar_keymaps(sbuf)
  render()
  refresh_sessions(true)
  refresh_status(true)
  start_timer()
  if state.sidebar_win and vim.api.nvim_win_is_valid(state.sidebar_win) then vim.api.nvim_set_current_win(state.sidebar_win) end
end

function M.restart()
  ensure_init()
  restart_workspace()
end

function M.active()
  return workspace_valid() and state.tabpage == vim.api.nvim_get_current_tabpage()
end

function M.set_return_tab(tab)
  if tab and vim.api.nvim_tabpage_is_valid(tab) and tab ~= state.tabpage then state.return_tab = tab end
end

function M.toggle()
  ensure_init()
  if state.tabpage and vim.api.nvim_tabpage_is_valid(state.tabpage) then
    local current = vim.api.nvim_get_current_tabpage()
    if current == state.tabpage then
      local target = state.return_tab
      if not (target and vim.api.nvim_tabpage_is_valid(target) and target ~= state.tabpage) then
        target = nil
        for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
          if tab ~= state.tabpage then
            target = tab
            break
          end
        end
      end
      if target then
        vim.api.nvim_set_current_tabpage(target)
      else
        vim.cmd 'tabnew'
        target = vim.api.nvim_get_current_tabpage()
      end
      state.return_tab = target
    else
      state.return_tab = current
      vim.api.nvim_set_current_tabpage(state.tabpage)
      if state.sidebar_win and vim.api.nvim_win_is_valid(state.sidebar_win) then vim.api.nvim_set_current_win(state.sidebar_win) end
    end
  else
    state.return_tab = vim.api.nvim_get_current_tabpage()
    M.open()
  end
end

return M
