local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("core", function()
  T.eq(vim.g.mapleader, " ", "leader is <Space>")
  T.eq(vim.g.maplocalleader, "\\", "local leader is \\")
  T.ok(vim.o.number and vim.o.relativenumber, "line numbers on")
  T.eq(vim.o.expandtab, true, "expandtab")
  T.eq(vim.o.shiftwidth, 2, "shiftwidth 2")
  T.eq(vim.o.undofile, true, "undofile")
  T.eq(vim.o.laststatus, 3, "global statusline")

  T.check_maps({
    { { "n", "i", "x" }, "<C-s>" },
    { "n", "<Esc>" },
    { { "n", "x" }, "<M-j>" },
    { { "n", "x" }, "<M-k>" },
    { "x", "<" },
    { "x", ">" },
    { "n", "n" },
    { "n", "N" },
    { "n", "gco" },
    { "n", "gcO" },
    { { "n", "t" }, "<C-h>" },
    { { "n", "t" }, "<C-j>" },
    { { "n", "t" }, "<C-k>" },
    { { "n", "t" }, "<C-l>" },
    { "n", "<C-Up>" },
    { "n", "<C-Down>" },
    { "n", "<C-Left>" },
    { "n", "<C-Right>" },
    { "n", "<leader>w-" },
    { "n", "<leader>w|" },
    { "n", "<leader>wd" },
    { "n", "<S-h>" },
    { "n", "<S-l>" },
    { "n", "<leader>bb" },
    { "t", "<Esc><Esc>" },
    { "n", "<leader>xq" },
    { "n", "<leader>xl" },
    { "n", "<leader>cd" },
    { "n", "]e" },
    { "n", "[e" },
    { "n", "]w" },
    { "n", "[w" },
    { "n", "<leader>l" },
    { "n", "<leader>qq" },
    { "n", "<leader>?" },
  })

  -- Review fix: terminal <C-hjkl> navigate splits but pass through inside floating terminals (lazygit)
  local nav = vim.fn.maparg("<C-h>", "t", false, true)
  T.eq(nav.expr, 1, "terminal <C-h> is an expr map")
  if nav.callback then
    T.eq(nav.callback(), "<cmd>wincmd h<cr>", "terminal <C-h> navigates in a split")
    local float = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true,
      { relative = "editor", row = 1, col = 1, width = 10, height = 3 })
    T.eq(nav.callback(), "<C-h>", "terminal <C-h> passes through in a float")
    vim.api.nvim_win_close(float, true)
  end

  -- 0.12's global gr* LSP defaults are removed so `gr` (references) fires instantly.
  for _, lhs in ipairs({ "grn", "grr", "gri", "grt", "grx", "gra" }) do
    T.eq(vim.fn.maparg(lhs, "n"), "", lhs .. " removed")
  end
  T.eq(vim.fn.maparg("gra", "x"), "", "gra (visual) removed")

  -- quickfix toggle really toggles
  local qf_open = function()
    return vim.fn.getqflist({ winid = 0 }).winid ~= 0
  end
  vim.fn.maparg("<leader>xq", "n", false, true).callback()
  T.ok(qf_open(), "<leader>xq opens quickfix")
  vim.fn.maparg("<leader>xq", "n", false, true).callback()
  T.ok(not qf_open(), "<leader>xq closes quickfix")

  -- kanagawa always names itself "kanagawa"; the wave theme is identified by its background
  T.eq(vim.g.colors_name, "kanagawa", "kanagawa colorscheme")
  T.eq(vim.api.nvim_get_hl(0, { name = "Normal" }).bg, 0x1F1F28, "wave background")
  T.ok(package.loaded["lualine"] ~= nil, "lualine loaded")
  T.ok(package.loaded["which-key"] ~= nil, "which-key loaded")

  for _, ev in ipairs({ "TextYankPost", "BufReadPost", "VimResized", "FileType", "FocusGained" }) do
    T.ok(#vim.api.nvim_get_autocmds({ group = "config", event = ev }) > 0, "autocmd " .. ev)
  end

  local want = {
    ["ft/docker-compose.yml"] = "yaml.docker-compose",
    ["ft/.github/workflows/ci.yml"] = "yaml.ghaction",
    ["ft/chart/templates/deployment.yaml"] = "helm",
    ["ft/chart/values.yaml"] = "yaml.helm-values",
    ["ft/plain.yaml"] = "yaml",
  }
  for file, ft in pairs(want) do
    T.eq(vim.filetype.match({ filename = T.fixtures .. "/" .. file }), ft, "filetype " .. file)
  end
end)
