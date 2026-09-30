-- Leaders must exist before lazy.nvim loads so plugin keymaps pick them up.
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"
-- Keep filetype plugins from mapping ]] / ]m etc. over our textobject moves.
vim.g.no_plugin_maps = true

require("config.options")
require("config.filetypes")
require("config.keymaps")
require("config.autocmds")
require("config.lazy")
