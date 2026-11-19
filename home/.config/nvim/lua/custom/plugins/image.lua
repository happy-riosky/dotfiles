-- snacks.image: Kitty 图片协议预览（支持图片文件与 Markdown 内联图片）。
-- https://github.com/folke/snacks.nvim/blob/main/docs/image.md

vim.pack.add { 'https://github.com/folke/snacks.nvim' }

require('snacks').setup {
  image = {
    enabled = true,
  },
}
