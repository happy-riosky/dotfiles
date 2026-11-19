scriptencoding utf-8
set encoding=utf-8

set nocompatible
set runtimepath^=~/.vim
syntax on

set shortmess+=I

" The backspace key has slightly unintuitive behavior by default. For example,
" by default, you can't backspace before the insertion point set with 'i'.
" This configuration makes backspace behave more reasonably, in that you can
" backspace over anything.
set backspace=indent,eol,start

" By default, Vim doesn't let you hide a buffer (i.e. have a buffer that isn't
" shown in any window) that has unsaved changes. This is to prevent you from "
" forgetting about unsaved changes and then quitting e.g. via `:qa!`. We find
" hidden buffers helpful enough to disable this protection. See `:help hidden`
" for more information on this.
set hidden

" This setting makes search case-insensitive when all characters in the string
" being searched are lowercase. However, the search becomes case-sensitive if
" it contains any capital letters. This makes searching more convenient.
set ignorecase
set smartcase

set incsearch

nmap Q <Nop> " 'Q' in normal mode enters Ex mode. You almost never want this.

" Disable audible bell because it's annoying.
set noerrorbells visualbell t_vb=

" Enable mouse support. You should avoid relying on this too much, but it can
" sometimes be convenient.
set mouse+=a

" ------------------------------------------------------------------------------
" Backup, undo an files
" ------------------------------------------------------------------------------

" Turn backup off, since most stuff is in SVN, git etc. anyway...
set nobackup
set nowb
set noswapfile

" ------------------------------------------------------------------------------
" UI config
" ------------------------------------------------------------------------------

set number
set relativenumber
set showcmd
set cursorline
filetype indent on
filetype plugin on
set wildmenu
set wildmode=longest,list,full
set showmatch
set shortmess-=S
set laststatus=2        " Show the status line at the bottom
set showtabline=2       " Keep the editor frame visible with a single tab
set noshowmode          " Lightline already shows the current mode
set signcolumn=yes      " Keep text aligned when signs appear
set fillchars=eob:\
set mouse+=a
set noerrorbells visualbell t_vb=
set splitbelow
set splitright
set linebreak
set scrolloff=12        " Keep cursor in approximately the middle of the screen
set updatetime=100      " Some plugins require fast updatetime
set ttyfast
set hlsearch

nnoremap <silent> <ESC> :nohlsearch<return><esc>

set termguicolors
if exists('&t_SI')
  let &t_SI = "\<Esc>[6 q"  " Steady beam in Insert mode
  let &t_EI = "\<Esc>[2 q"  " Steady block outside Insert mode
endif

let g:lightline = {
  \ 'colorscheme': 'tinty',
  \ 'active': {
  \   'left': [ [ 'mode', 'paste' ], [ 'readonly', 'filename', 'modified' ] ],
  \   'right': [ [ 'lineinfo' ], [ 'percent' ], [ 'filetype', 'fileencoding', 'fileformat' ] ]
  \ },
  \ 'inactive': {
  \   'left': [ [ 'filename' ] ],
  \   'right': [ [ 'lineinfo' ] ]
  \ },
  \ 'component': {
  \   'filename': '%f',
  \   'lineinfo': '%3l:%-2v'
  \ }
  \ }

" ------------------------------------------------------------------------------
" configure editor with tabs and nice stuff...
" ------------------------------------------------------------------------------

set expandtab           " enter spaces when tab is pressed
set textwidth=120       " break lines when line length increases
set tabstop=2           " use 2 spaces to represent tab
set softtabstop=2
set shiftwidth=2        " number of spaces to use for auto indent
set autoindent          " copy indent from current line when starting a new line

set backspace=indent,eol,start
set ruler               " show line and column number
set showcmd             " show (partial) command in status line

" ------------------------------------------------------------------------------
" Movement
" ------------------------------------------------------------------------------

nmap <silent> <c-k> :wincmd k<CR>
nmap <silent> <c-j> :wincmd j<CR>
nmap <silent> <c-h> :wincmd h<CR>
nmap <silent> <c-l> :wincmd l<CR>

nmap j gj
nmap k gk

noremap J 10j
noremap K 10k

nnoremap <C-d> <C-d>zz
nnoremap <C-u> <C-u>zz

map H ^
map L $

vnoremap <Tab> >>
vnoremap <S-Tab> <<

" ------------------------------------------------------------------------------
" Undo
" ------------------------------------------------------------------------------
set undofile " Maintain undo history between sessions
set undodir=~/.vim/undodir

" ------------------------------------------------------------------------------
" Use Leader
" ------------------------------------------------------------------------------

let mapleader = " "

" use macros faster
nnoremap <Leader>a :normal @
nnoremap <Leader>- :sp<CR>
nnoremap <Leader>" :sp<CR>
nnoremap <Leader>\| :vsp<CR>
nnoremap <Leader>% :vsp<CR>

"  { } tz  --  tmux-like window management: swap split with prev/next
"  (wraps around, focus follows the buffer like `swap-window -d`) under the
"  C-w window prefix, and zoom toggle (current split to its own tab and back)
function! s:SwapWindow(dir) abort
  let l:last = winnr('$')
  if l:last == 1
    return
  endif
  let l:cur = winnr()
  " 1..last 环形步进一行（vim 的 % 对负数取负余，须保持操作数非负）
  let l:target = a:dir > 0 ? l:cur % l:last + 1 : (l:cur + l:last - 2) % l:last + 1
  let l:cur_buf = winbufnr(l:cur)
  let l:target_buf = winbufnr(l:target)
  let l:cur_win = win_getid(l:cur)
  let l:target_win = win_getid(l:target)
  try
    call win_execute(l:target_win, 'buffer ' . l:cur_buf)
    call win_execute(l:cur_win, 'buffer ' . l:target_buf)
    call win_gotoid(l:target_win)
  catch
    " 半程交换回滚：target 还原自己的旧 buffer（首步即败时为无害 no-op）
    silent! call win_execute(l:target_win, 'buffer ' . l:target_buf)
  endtry
endfunction
nnoremap <silent> <C-w>{ :call <SID>SwapWindow(-1)<CR>
nnoremap <silent> <C-w>} :call <SID>SwapWindow(1)<CR>

function! s:ZoomToggle() abort
  if exists('t:zoom_src')
    let l:src = t:zoom_src
    unlet t:zoom_src
    execute 'tabclose | tabnext' l:src
  else
    let l:src = tabpagenr()
    tab split
    let t:zoom_src = l:src
  endif
endfunction
nnoremap <silent> <Leader>tz :call <SID>ZoomToggle()<CR>

" fly between files
nnoremap <Leader>b :ls<CR>:b<space>
nnoremap <Leader>m :marks<CR>:'

nmap <Leader>w :w<CR>
nmap <Leader>q :q<CR>
nmap <Leader>wq :wq<CR>
nmap <Leader>qa :qa<CR>
nmap <Leader>Q :q!<CR>

nmap <Leader>y "+y
nmap <Leader>d "+d
vmap <Leader>y "+y
vmap <Leader>d "+d
nmap <Leader>p "+p
nmap <Leader>P "+P
vmap <Leader>p "+p
vmap <Leader>P "+P

nnoremap <Leader>1 1gt<CR>
nnoremap <Leader>2 2gt<CR>
nnoremap <Leader>3 3gt<CR>
nnoremap <Leader>4 4gt<CR>
nnoremap <Leader>5 5gt<CR>
nnoremap <Leader>6 6gt<CR>
nnoremap <Leader>7 7gt<CR>
nnoremap <Leader>8 8gt<CR>
nnoremap <Leader>9 9gt<CR>
nnoremap <Leader>n :tabnew<CR>
nnoremap <Leader>x :tabclose<CR>
nnoremap <Leader>, :tabprevious<CR>
nnoremap <Leader>. :tabnext<CR>
nnoremap <Leader>< :tabm -1<CR>
nnoremap <Leader>> :tabm +1<CR>

nnoremap <Leader>v <C-v>
" work with https://github.com/tpope/vim-commentary
map <Leader>c gcc<CR>

" ------------------------------------------------------------------------------
" Custom commands
" ------------------------------------------------------------------------------
"  Use Hc to enable and disanle the appearance of the 80th column
command Hc call ToggleColorColumn()
function ToggleColorColumn()
    if &colorcolumn != ""
        set cc=
        highlight clear ColorColumn
    else
        set cc=80
        " highlight ColorColumn ctermbg=darkgrey guibg=darkgrey
    endif
endfunction
" ------------------------------------------------------------------------------
" Snippets / Abbrev
" ------------------------------------------------------------------------------
iabbrev ,c int main() {<CR><tab><CR>}
" from: https://www.reddit.com/r/neovim/comments/16mijcz/anyone_here_use_iabbrev/
iabbrev <expr> ,d strftime('%Y-%m-%d')
iabbrev <expr> ,t strftime('%Y-%m-%d %T ')
inoreabbrev <expr> ,u system('uuidgen')->trim()->tolower()

" ------------------------------------------------------------------------------
" Plugins
" ------------------------------------------------------------------------------
packloadall

" 配色跟随 tinty：source tinted-vim 生成的调色板文件（暴露 g:tinted_gui*，
" 供高亮组与 lightline tinty colorscheme 使用），FocusGained 时重新 source
" 并重建 lightline palette（tmux 内焦点事件由 tmux-sensible 的
" focus-events on 传递；SSH 裸用无焦点事件，下次打开刷新——与 nvim 同款
" 限制）。无 tinty 的机器回退 catppuccin_frappe（catppuccin/vim 插件自带，
" 须在 packloadall 之后才可 colorscheme）。
let s:tinty_colors = expand('~/.local/share/tinted-theming/tinty/base16-vim-colors-file.vim')
if filereadable(s:tinty_colors)
  let g:tinted_colorspace = 256
  execute 'source' fnameescape(s:tinty_colors)
  augroup dotfiles_tinty
    autocmd!
    autocmd FocusGained * call s:TintyRefresh()
  augroup END
else
  colorscheme catppuccin_frappe
endif

function! s:TintyRefresh() abort
  if !filereadable(s:tinty_colors)
    return
  endif
  execute 'source' fnameescape(s:tinty_colors)
  " 重建 lightline palette：unlet 缓存 → 重载 colorscheme → 重新应用
  unlet! g:lightline#colorscheme#tinty#palette
  runtime autoload/lightline/colorscheme/tinty.vim
  call lightline#colorscheme()
endfunction

let g:ctrlp_map = '<c-p>'
let g:ctrlp_cmd = 'CtrlP'

let g:clang_library_path = '/usr/lib/llvm-10/lib/libclang-10.so.1'

" Easymotion
" ------------------------------------------------------------------------------
let g:EasyMotion_smartcase = 1
map <Leader> <Plug>(easymotion-prefix)

map <Leader>h <Plug>(easymotion-b)
map <Leader>j <Plug>(easymotion-j)
map <Leader>k <Plug>(easymotion-k)
map <Leader>l <Plug>(easymotion-w)

" NERDTree
" ------------------------------------------------------------------------------
map <C-n> :NERDTreeToggle<CR>
map <Leader>e :NERDTreeToggle<CR>
let NERDTreeShowHidden=1
augroup nerdtree_panel
  autocmd!
  autocmd FileType nerdtree setlocal wincolor=NerdTreePanel
augroup END
autocmd bufenter * if (winnr("$") == 1 && exists("b:NERDTree") && b:NERDTree.isTabTree()) | q | endif

" vim-tmux-navigator
" ------------------------------------------------------------------------------
let g:tmux_navigator_no_mappings = 1

nnoremap <silent> {Left-Mapping} :<C-U>TmuxNavigateLeft<cr>
nnoremap <silent> {Down-Mapping} :<C-U>TmuxNavigateDown<cr>
nnoremap <silent> {Up-Mapping} :<C-U>TmuxNavigateUp<cr>
nnoremap <silent> {Right-Mapping} :<C-U>TmuxNavigateRight<cr>
nnoremap <silent> {Previous-Mapping} :<C-U>TmuxNavigatePrevious<cr>
