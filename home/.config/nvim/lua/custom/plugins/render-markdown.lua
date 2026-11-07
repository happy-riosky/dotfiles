-- render-markdown.nvim: Markdown 渲染（<leader>tm 切换，insert 模式显示原文）。
-- 标题：nf-md-format_header_1..6 inline；前景链接 tinty 的 base16 语义组（顺序见
-- heading_slots），零硬编码随主题；backgrounds 置空 → 无背景条；无 tinty 保持默认。
-- 模板块：custom_handlers.html 通配成对标签（含单字，如 <template>），
-- 跳过 ``` / ~~~ 围栏内容；隐藏标签并按行铺满底色；嵌套按 gui01/gui02 两档区分。

vim.pack.add { 'https://github.com/MeanderingProgrammer/render-markdown.nvim' }

-- 08 red, 09 orange, 0A yellow, 0B green, 0C teal, 0D blue, 0E magenta, 0F brown
local heading_slots = { '08', '09', '0A', '0B', '0C', '0D' }

local function render_hl()
  if vim.fn.hlexists 'tinted_gui08' == 0 then
    vim.api.nvim_set_hl(0, 'RenderMarkdownTemplateBg', { link = 'ColorColumn' })
    vim.api.nvim_set_hl(0, 'RenderMarkdownTemplateBgNested', { link = 'CursorLine' })
    local info = vim.api.nvim_get_hl(0, { name = 'DiagnosticInfo' })
    local bg = vim.api.nvim_get_hl(0, { name = 'ColorColumn' })
    local nested = vim.api.nvim_get_hl(0, { name = 'CursorLine' })
    vim.api.nvim_set_hl(0, 'RenderMarkdownTemplateTag', { fg = info.fg, bg = bg.bg })
    vim.api.nvim_set_hl(
      0,
      'RenderMarkdownTemplateTagNested',
      { fg = info.fg, bg = nested.bg }
    )
    return
  end
  for i, slot in ipairs(heading_slots) do
    local link = { link = ('tinted_gui%s'):format(slot) }
    -- 图标/sign（插件组）+ 标题正文（否则模板 @markup.heading → Title 六级同蓝）
    vim.api.nvim_set_hl(0, ('RenderMarkdownH%d'):format(i), link)
    vim.api.nvim_set_hl(0, ('@markup.heading.%d.markdown'):format(i), link)
  end
  -- 模板底色：外层 gui01（同代码块 ColorColumn），嵌套 gui02 深一档。
  local surface = vim.api.nvim_get_hl(0, { name = 'tinted_gui01' }).fg
  local nested = vim.api.nvim_get_hl(0, { name = 'tinted_gui02' }).fg
  local blue = vim.api.nvim_get_hl(0, { name = 'tinted_gui0D' }).fg
  vim.api.nvim_set_hl(
    0,
    'RenderMarkdownTemplateBg',
    surface and { bg = surface } or { link = 'ColorColumn' }
  )
  vim.api.nvim_set_hl(
    0,
    'RenderMarkdownTemplateBgNested',
    nested and { bg = nested } or (surface and { bg = surface } or { link = 'CursorLine' })
  )
  -- 块首标签文字：蓝色（base16 0D），底色与所在块一致。
  vim.api.nvim_set_hl(
    0,
    'RenderMarkdownTemplateTag',
    blue and { fg = blue, bg = surface } or { link = 'DiagnosticInfo' }
  )
  vim.api.nvim_set_hl(
    0,
    'RenderMarkdownTemplateTagNested',
    blue and { fg = blue, bg = nested } or { link = 'DiagnosticInfo' }
  )
end

local template_query ---@type vim.treesitter.Query?
local fence_query ---@type vim.treesitter.Query?
local fence_cache = {} ---@type table<integer, { tick: integer, ranges: integer[][] }>

local function fenced_ranges(buf)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local cached = fence_cache[buf]
  if cached and cached.tick == tick then
    return cached.ranges
  end
  fence_query = fence_query
    or vim.treesitter.query.parse('markdown', '(fenced_code_block) @fence')
  local ranges = {}
  local parser = vim.treesitter.get_parser(buf)
  parser:parse()
  parser:for_each_tree(function(tree, language)
    if language:lang() ~= 'markdown' then
      return
    end
    for _, node in fence_query:iter_captures(tree:root(), buf) do
      ranges[#ranges + 1] = { node:range() }
    end
  end)
  fence_cache[buf] = { tick = tick, ranges = ranges }
  return ranges
end

local function in_fenced_code(buf, root)
  local start_row, _, end_row = root:range()
  for _, range in ipairs(fenced_ranges(buf)) do
    if start_row >= range[1] and end_row <= range[3] then
      return true
    end
  end
  return false
end

local function only_tag_on_line(buf, node)
  local start_row, start_col, end_row, end_col = node:range()
  if start_row ~= end_row then
    return false
  end
  local line = vim.api.nvim_buf_get_lines(buf, start_row, start_row + 1, false)[1] or ''
  return line:sub(1, start_col):match '^%s*$' ~= nil
    and line:sub(end_col + 1):match '^%s*$' ~= nil
end

local function tag_name(start_tag, buf)
  for child in start_tag:iter_children() do
    if child:type() == 'tag_name' then
      return vim.treesitter.get_node_text(child, buf)
    end
  end
end

local function element_depth(node)
  local depth = 0
  local parent = node:parent()
  while parent do
    if parent:type() == 'element' then
      depth = depth + 1
    end
    parent = parent:parent()
  end
  return depth
end

local function element_info(node, buf)
  local start_tag, end_tag
  for child in node:iter_children() do
    local kind = child:type()
    if kind == 'start_tag' then
      start_tag = child
    elseif kind == 'end_tag' then
      end_tag = child
    end
  end
  local name = start_tag and tag_name(start_tag, buf)
  if
    not (
      start_tag
      and end_tag
      and name
      and only_tag_on_line(buf, start_tag)
      and only_tag_on_line(buf, end_tag)
    )
  then
    return nil
  end
  local start_row, start_col, start_end_row, start_end_col = start_tag:range()
  local end_row, end_col, end_end_row, end_end_col = end_tag:range()
  return {
    name = name,
    start_row = start_row,
    start_col = start_col,
    start_end_row = start_end_row,
    start_end_col = start_end_col,
    end_row = end_row,
    end_col = end_col,
    end_end_row = end_end_row,
    end_end_col = end_end_col,
    depth = element_depth(node),
  }
end

local function element_query()
  template_query = template_query
    or vim.treesitter.query.parse('html', [[
      (element
        (start_tag)
        (end_tag)) @element
    ]])
  return template_query
end

local template_cache = {} ---@type table<integer, { tick: integer, ranges: integer[][], seen: table<string, boolean> }>

local function template_ranges(buf)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local cached = template_cache[buf]
  if cached and cached.tick == tick then
    return cached.ranges
  end
  local cache = { tick = tick, ranges = {}, seen = {} }
  template_cache[buf] = cache
  local parser = vim.treesitter.get_parser(buf)
  local has_html = false
  parser:for_each_tree(function(_, language)
    if language:lang() == 'html' then
      has_html = true
    end
  end)
  if not has_html then
    return cache.ranges
  end
  -- Full parse once per changedtick so long blocks get their end tag.
  parser:parse()
  local query = element_query()
  parser:for_each_tree(function(tree, language)
    if language:lang() ~= 'html' then
      return
    end
    local root = tree:root()
    if in_fenced_code(buf, root) then
      return
    end
    for _, node in query:iter_captures(root, buf) do
      local info = element_info(node, buf)
      if info then
        local key = ('%d:%d'):format(info.start_row, info.end_row)
        if not cache.seen[key] then
          cache.seen[key] = true
          cache.ranges[#cache.ranges + 1] = { info.start_row, info.end_row, info.depth }
        end
      end
    end
  end)
  return cache.ranges
end

local function template_depth(buf, row)
  local depth = nil
  for _, range in ipairs(template_ranges(buf)) do
    if row >= range[1] and row <= range[2] then
      depth = math.max(depth or 0, range[3] or 0)
    end
  end
  return depth
end

local function in_template(buf, row)
  return template_depth(buf, row) ~= nil
end

local function parse_html(ctx)
  if in_fenced_code(ctx.buf, ctx.root) then
    return {}
  end
  local marks = {}
  for _, node in element_query():iter_captures(ctx.root, ctx.buf) do
    local info = element_info(node, ctx.buf)
    if info then
      local start_row, start_col, end_row, end_col = info.start_row, info.start_col, info.end_row, info.end_col
      local depth, name = info.depth, info.name
      local highlight = depth > 0 and 'RenderMarkdownTemplateBgNested' or 'RenderMarkdownTemplateBg'
      local label = depth > 0 and 'RenderMarkdownTemplateTagNested' or 'RenderMarkdownTemplateTag'
      marks[#marks + 1] = {
        conceal = true,
        start_row = start_row,
        start_col = start_col,
        opts = { end_row = info.start_end_row, end_col = info.start_end_col, conceal = '' },
      }
      marks[#marks + 1] = {
        conceal = true,
        start_row = end_row,
        start_col = end_col,
        opts = { end_row = info.end_end_row, end_col = info.end_end_col, conceal = '' },
      }
      marks[#marks + 1] = {
        conceal = true,
        start_row = start_row,
        start_col = start_col,
        opts = {
          virt_text = { { '󰈙 ' .. name, label } },
          virt_text_pos = 'inline',
        },
      }
      marks[#marks + 1] = {
        conceal = true,
        start_row = end_row,
        start_col = end_col,
        opts = {
          virt_text = { { '/' .. name, label } },
          virt_text_pos = 'inline',
        },
      }
      for row = start_row, end_row do
        marks[#marks + 1] = {
          conceal = false,
          start_row = row,
          start_col = 0,
          opts = {
            end_row = row + 1,
            end_col = 0,
            hl_group = highlight,
            hl_eol = true,
            priority = 130 + depth,
          },
        }
      end
    end
  end
  return marks
end

local markdown_handler = require('render-markdown.handler.markdown')
local markdown_inline_handler = require('render-markdown.handler.markdown_inline')

local function filter_template_marks(buf, marks)
  local result = {}
  for _, mark in ipairs(marks) do
    if not in_template(buf, mark.start_row) then
      result[#result + 1] = mark
    end
  end
  return result
end

local function raw_conceal_marks(ctx, language)
  local query = vim.treesitter.query.get(language, 'highlights')
  if not query then
    return {}
  end
  local marks = {}
  local seen = {}
  for _, node, metadata in query:iter_captures(ctx.root, ctx.buf) do
    if metadata and metadata.conceal == '' and metadata.conceal_lines == nil then
      local row, col = node:range()
      local depth = template_depth(ctx.buf, row)
      if depth then
        local text = vim.treesitter.get_node_text(node, ctx.buf)
        local key = ('%d:%d:%s'):format(row, col, text)
        if not seen[key] then
          seen[key] = true
          local background = depth > 0 and 'RenderMarkdownTemplateBgNested' or 'RenderMarkdownTemplateBg'
          marks[#marks + 1] = {
            conceal = true,
            start_row = row,
            start_col = col,
            opts = {
              virt_text = { { text, background } },
              virt_text_pos = 'inline',
            },
          }
        end
      end
    end
  end
  return marks
end

local function parse_markdown(ctx)
  local marks = filter_template_marks(ctx.buf, markdown_handler.parse(ctx))
  vim.list_extend(marks, raw_conceal_marks(ctx, 'markdown'))
  return marks
end

local function parse_markdown_inline(ctx)
  local marks = filter_template_marks(ctx.buf, markdown_inline_handler.parse(ctx))
  vim.list_extend(marks, raw_conceal_marks(ctx, 'markdown_inline'))
  return marks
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
  html = {
    -- 模板标签由 custom_handlers.html 通配处理，不再逐项配置。
    tag = {},
  },
  custom_handlers = {
    html = { extends = true, parse = parse_html },
    markdown = { parse = parse_markdown },
    markdown_inline = { parse = parse_markdown_inline },
  },
}

render_hl()
-- tinty 切主题 / 手动 :colorscheme hi clear 后重放
vim.api.nvim_create_autocmd('FocusGained', { callback = render_hl })
vim.api.nvim_create_autocmd('ColorScheme', { callback = render_hl })
vim.api.nvim_create_autocmd('BufWipeout', {
  callback = function(args)
    fence_cache[args.buf] = nil
    template_cache[args.buf] = nil
  end,
})

vim.keymap.set('n', '<leader>tm', '<cmd>RenderMarkdown toggle<CR>', { desc = '[T]oggle [M]arkdown render' })
