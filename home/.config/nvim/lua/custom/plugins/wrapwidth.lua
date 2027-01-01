-- wrapwidth.nvim: 长行按固定列宽虚拟折行（只影响显示，不改文件内容）
-- https://github.com/rickhowe/wrapwidth

vim.pack.add { 'https://github.com/rickhowe/wrapwidth' }

local WIDTH = 100

vim.api.nvim_create_autocmd('BufWinEnter', {
  group = vim.api.nvim_create_augroup('wrapwidth-fixed-column', { clear = true }),
  callback = function(args)
    local bo = vim.bo[args.buf]
    -- 固定列宽插入的虚拟空格会干扰 Markdown 渲染，保留原生折行。
    -- TXT 小说较长，窗口选项或宽度变化时不应为整本书重建虚拟空格。
    if bo.buftype ~= '' or bo.filetype == 'markdown' or vim.api.nvim_buf_get_name(args.buf):lower():match '%.txt$' then return end
    vim.cmd(('Wrapwidth %d'):format(WIDTH))
  end,
})
