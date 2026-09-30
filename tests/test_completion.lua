local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local function type_in_new_buffer(keys)
  vim.cmd.enew({ bang = true })
  vim.api.nvim_feedkeys(vim.keycode(keys), "tx", false)
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

T.run("completion", function()
  T.ok(package.loaded["blink.cmp"] ~= nil, "blink.cmp loaded at startup")
  local caps = vim.lsp.config["*"] and vim.lsp.config["*"].capabilities
  T.eq(vim.tbl_get(caps or {}, "textDocument", "completion", "completionItem", "snippetSupport"), true,
    "blink capabilities applied to every server")

  local opts = T.plugin_opts("blink.cmp")
  local keymap = opts.keymap or {}
  local tab = keymap["<Tab>"] or {}
  T.eq(keymap.preset, "enter", "enter preset: <CR> accepts, <C-k> signature")
  T.eq(type(tab[1]), "function", "<Tab> tries Copilot first")
  T.eq({ tab[2], tab[3] }, { "snippet_forward", "fallback" }, "<Tab> fallbacks")
  local sources = vim.tbl_get(opts, "sources", "default") or {}
  T.ok(not vim.tbl_contains(sources, "copilot"), "copilot is not a completion source")
  T.ok(vim.tbl_contains(sources, "lazydev"), "lazydev source present")

  -- Review Focus 3: with nothing to accept, keys keep their plain meaning
  T.eq(type_in_new_buffer("i<Tab>x<Esc>"), { "  x" }, "<Tab> indents when nothing to accept")
  T.eq(type_in_new_buffer("iab<CR>cd<Esc>"), { "ab", "cd" }, "<CR> inserts a newline with no menu")
end)
