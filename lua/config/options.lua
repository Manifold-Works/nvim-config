local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.termguicolors = true
opt.mouse = "a"
opt.clipboard = vim.env.SSH_TTY and "" or "unnamedplus"
opt.undofile = true
opt.ignorecase = true
opt.smartcase = true
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.shiftround = true
opt.smartindent = true
opt.wrap = false
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.splitbelow = true
opt.splitright = true
opt.splitkeep = "screen"
opt.updatetime = 200
opt.timeoutlen = 300
opt.confirm = true
opt.laststatus = 3
opt.showmode = false
opt.completeopt = "menu,menuone,noselect"
opt.inccommand = "split"
opt.list = true
opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }
opt.fillchars = { eob = " ", fold = " ", foldsep = " " }
opt.foldlevel = 99 -- folds exist (treesitter.lua) but start open
opt.foldtext = "" -- show the folded line itself, highlighted
opt.winborder = "rounded"
opt.conceallevel = 2
opt.virtualedit = "block"
opt.grepprg = "rg --vimgrep"
opt.grepformat = "%f:%l:%c:%m"
opt.spelllang = { "en" }

vim.diagnostic.config({
  severity_sort = true,
  underline = true,
  signs = true,
  virtual_text = { spacing = 2, source = "if_many" },
  float = { source = "if_many" },
})
