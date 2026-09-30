local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("treesitter", function()
  local ok, spec = pcall(require, "plugins.treesitter")
  T.ok(ok, "plugins.treesitter loads")
  local want = ok and spec[1].opts.parsers or {}
  local installed = require("nvim-treesitter").get_installed("parsers")
  for _, p in ipairs(want) do
    T.ok(vim.tbl_contains(installed, p), "parser installed: " .. p)
  end

  local files = {
    "lang/sample.ts",
    "lang/sample.py",
    "lang/go/main.go",
    "lang/sample.lua",
    "lang/sample.c",
    "lang/sample.sh",
    "lang/sample.yaml",
    "lang/sample.json",
    "lang/Dockerfile",
    "lang/main.tf",
    "lang/sample.toml",
    "lang/rust/src/main.rs",
    "lang/sample.cs",
    "ft/docker-compose.yml",
    "ft/.github/workflows/ci.yml",
    "ft/chart/templates/deployment.yaml",
  }
  for _, f in ipairs(files) do
    vim.cmd.edit(T.fixtures .. "/" .. f)
    local buf = vim.api.nvim_get_current_buf()
    T.ok(vim.treesitter.highlighter.active[buf] ~= nil, "highlight active: " .. f)
  end

  vim.cmd.edit(T.fixtures .. "/lang/sample.lua")
  T.ok(vim.bo.indentexpr:find("nvim%-treesitter") ~= nil, "treesitter indentexpr on lua")

  T.check_maps({
    { { "n", "x", "o" }, "]f" },
    { { "n", "x", "o" }, "[f" },
    { { "n", "x", "o" }, "]c" },
    { { "n", "x", "o" }, "[c" },
    { { "n", "x", "o" }, "]a" },
    { { "n", "x", "o" }, "[a" },
  })
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal ]f")
  T.eq(vim.fn.line("."), 5, "]f jumps to the next function")
  vim.cmd("normal [f")
  T.eq(vim.fn.line("."), 1, "[f jumps back")

  -- Review Focus 2: buffers with no parser stay quiet
  vim.cmd.edit(T.fixtures .. "/ft/notes.txt")
  T.ok(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] == nil, "no highlighter on .txt")
  vim.cmd.enew()
  T.ok(pcall(function()
    vim.bo.filetype = "definitely_not_a_language"
  end), "unknown filetype raises no error")
end)
