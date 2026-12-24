-- wrapwidth.nvim: 长行按固定列宽虚拟折行（只影响显示，不改文件内容）
-- https://github.com/rickhowe/wrapwidth

vim.pack.add { 'https://github.com/rickhowe/wrapwidth' }

local WIDTH = 100

vim.api.nvim_create_autocmd('BufWinEnter', {
  group = vim.api.nvim_create_augroup('wrapwidth-fixed-column', { clear = true }),
  callback = function(args)
    if vim.bo[args.buf].buftype ~= '' then return end
    vim.cmd(('Wrapwidth %d'):format(WIDTH))
  end,
})
