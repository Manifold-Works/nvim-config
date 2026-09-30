local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("style", function()
  -- file icons: mini.icons, also standing in for nvim-web-devicons (lualine, other plugins)
  local ok, icons = pcall(require, "mini.icons")
  T.ok(ok and icons.get("file", "init.lua") ~= nil, "mini.icons gives file icons")
  local dev_ok, dev = pcall(require, "nvim-web-devicons")
  T.ok(dev_ok and dev.get_icon("init.lua", "lua") ~= nil, "nvim-web-devicons is served by mini.icons")

  -- snacks statuscolumn and scope
  local snacks = T.plugin_opts("snacks.nvim")
  T.eq(vim.tbl_get(snacks, "statuscolumn", "enabled"), true, "snacks statuscolumn enabled")
  T.eq(vim.tbl_get(snacks, "scope", "enabled"), true, "snacks scope enabled")
  T.ok(vim.o.statuscolumn:find("snacks") ~= nil, "statuscolumn drawn by snacks")

  -- treesitter folding, everything open by default
  vim.cmd.edit(T.fixtures .. "/lang/sample.lua")
  vim.treesitter.get_parser(0):parse()
  T.eq(vim.wo.foldmethod, "expr", "foldmethod expr")
  T.ok(vim.wo.foldexpr:find("treesitter") ~= nil, "treesitter foldexpr")
  T.eq(vim.wo.foldlevel, 99, "folds open by default")
  T.ok(vim.fn.foldlevel(2) > 0, "function body is foldable")
  vim.cmd.edit(T.fixtures .. "/ft/notes.txt")
  T.ok(vim.wo.foldmethod ~= "expr", "no treesitter folds without a parser")

  -- sticky context
  T.ok(package.loaded["treesitter-context"] ~= nil, "treesitter-context loaded")

  -- TODO comments: highlighted and searchable (]t/[t stay Neovim's built-in tag navigation)
  T.check_maps({ { "n", "<leader>st" } })
  vim.cmd.enew()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "local a = 1", "-- TODO: tidy this", "local b = 2" })
  vim.bo.filetype = "lua"
  vim.treesitter.get_parser(0):parse()
  T.ok(T.wait(5000, function()
    local ns = vim.api.nvim_get_namespaces()["todo-comments"]
    return ns ~= nil and #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {}) > 0
  end), "TODO comment highlighted")
  local ok_pick, picker = pcall(Snacks.picker.todo_comments, { cwd = T.fixtures })
  T.ok(ok_pick and T.wait(10000, function()
    return #picker:items() > 0
  end), "<leader>st picker finds TODOs")
  if ok_pick then
    picker:close()
  end
end)
