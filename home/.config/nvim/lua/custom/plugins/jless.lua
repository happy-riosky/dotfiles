-- jless.nvim: read .json/.jsonl as humans — collapsible tree powered by a
-- patched jless (string values render raw, no quotes/escapes). Files open as
-- raw text by default; <leader>tj toggles the current file's rendered view.
-- Keys inside a view: jkhl move/expand, c/e deep collapse/expand, / ? search,
-- yv raw value, yq jq path, yy folded value, R re-render at window width,
-- q quit. :JlessView <file> opens any JSON/JSONL file this way.
-- Build (patched jless via cargo) runs from the PackChanged autocmd in
-- init.lua after install/update.

vim.pack.add { 'https://github.com/wusche1/jless.nvim' }

local jless = require 'jless'
jless.setup { pattern = false }

-- Cursor bridge: the plugin syncs the cursor one-way only (after each
-- forwarded key, the nvim cursor snaps onto jless's focused ▶/▼ row), so
-- nvim-native motions (flash.nvim, w/b, }, mouse clicks) move the nvim cursor
-- but jless never learns — the cursor bounces back on the next keypress.
-- Bridge the other direction: a cursor move records the target row and a
-- chase loop re-sends the remaining delta ("<n>j"/"<n>k"; jless supports
-- counts) until its focus lands there. Newer moves during a chase retarget
-- the loop instead of being dropped. Rows jless can't focus (the empty
-- filler lines below the render, which flash happily labels) stall the
-- chase: after two no-progress steps the cursor snaps to the actual focus —
-- jless is the authority. Column is ignored: jless focus is row-only.
local jview = require 'jless.view'
local orig_open = jview.open
jview.open = function(file, buf, opts, jless_bin)
  orig_open(file, buf, opts, jless_bin)
  vim.b[buf].jless_view = true

  -- Automatic BufReadCmd is disabled, so preserve R's :edit-based re-render
  -- with a one-shot handler for this file only.
  local orig_r = vim.fn.maparg('R', 'n', false, true).callback
  vim.keymap.set('n', 'R', function()
    vim.api.nvim_create_autocmd('BufReadCmd', {
      pattern = file,
      once = true,
      callback = function(ev) jless.view(file, ev.buf) end,
    })
    orig_r()
  end, { buffer = buf })

  local pending, chasing, last_focus, misses, steps, last_seen_row = nil, false, nil, 0, 0, nil

  local focused_row = function()
    for i, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
      if l:find('▶', 1, true) or l:find('▼', 1, true) then return i end
    end
  end

  local set_cursor_row = function(row)
    local win = vim.fn.win_getid(vim.fn.bufwinnr(buf))
    if win > 0 then pcall(vim.api.nvim_win_set_cursor, win, { row, 0 }) end
  end

  local function chase()
    local ok = pcall(function()
      local focus = focused_row()
      local job = vim.b[buf].terminal_job_id
      if not focus or not pending or not job then
        pending, chasing = nil, false
        return
      end
      if focus == pending then
        pending, chasing = nil, false
        return set_cursor_row(focus)
      end
      if focus == last_focus then
        misses = misses + 1
        if misses >= 2 then -- target row isn't focusable: jless wins
          pending, chasing = nil, false
          return set_cursor_row(focus)
        end
      else
        misses = 0
      end
      steps = steps + 1
      if steps > 25 then
        pending, chasing = nil, false
        return set_cursor_row(focus)
      end
      last_focus = focus
      local delta = pending - focus
      pcall(vim.fn.chansend, job, math.abs(delta) .. (delta > 0 and 'j' or 'k'))
      vim.defer_fn(chase, 60)
    end)
    if not ok then pending, chasing = nil, false end -- never wedge the bridge
  end

  vim.api.nvim_create_autocmd('CursorMoved', {
    buffer = buf,
    desc = 'jless: drive jless focus from nvim cursor moves',
    callback = function()
      local focus = focused_row()
      if not focus then return end
      local row = vim.fn.line '.'
      -- Terminal buffers also fire CursorMoved as artifacts of jless
      -- re-rendering (nvim's cursor row unchanged). Distinguish by row: a
      -- changed row is a user move (flash, w/b, mouse) to chase; an unchanged
      -- row while focus moved elsewhere means jless moved under the cursor
      -- (forwarded key) — adopt its position instead of chasing it back,
      -- which would silently revert every forwarded keypress.
      if chasing then
        if row == focus then
          pending = nil -- plugin sync after a forwarded key: newer intent
        elseif row ~= last_seen_row then
          pending = row -- user re-targeted mid-chase
        end
      elseif row == focus then
        pending = nil
      elseif row == last_seen_row then
        set_cursor_row(focus) -- jless moved: cursor follows (idempotent sync)
        last_seen_row = focus
        return
      else
        pending = row
        chasing, last_focus, misses, steps = true, nil, 0, 0
        chase()
      end
      last_seen_row = row
    end,
  })
end

local function toggle()
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if not file:match '%.jsonl?$' then
    return vim.notify('jless: current buffer is not a JSON/JSONL file', vim.log.levels.WARN)
  end

  if vim.b[buf].jless_view then
    vim.api.nvim_buf_delete(buf, { force = true })
    vim.cmd.edit(vim.fn.fnameescape(file))
    return
  end

  if vim.bo[buf].modified then
    return vim.notify('jless: save the file before rendering', vim.log.levels.WARN)
  end
  jless.view(file, buf)
end

vim.keymap.set('n', '<leader>tj', toggle, { desc = '[T]oggle [J]less render' })
