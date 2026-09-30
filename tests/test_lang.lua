local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("lang", function()
  vim.cmd.edit(T.fixtures .. "/lang/rust/src/main.rs")
  local buf = vim.api.nvim_get_current_buf()
  T.ok(T.wait(tonumber(vim.env.LSP_WAIT or 60000), function()
    return #vim.lsp.get_clients({ bufnr = buf, name = "rust-analyzer" }) > 0
  end), "rust-analyzer attached via rustaceanvim")
  T.ok(vim.fn.exists(":RustLsp") == 2, ":RustLsp exists")
  T.check_maps({
    { "n", "K" },
    { "n", "<leader>cx" },
    { "n", "<leader>ct" },
    { "n", "<leader>ce" },
    { "n", "<leader>cE" },
    { "n", "<leader>ck" },
    { "n", "<leader>cD" },
  })
  T.eq(vim.fn.maparg("K", "n", false, true).buffer, 1, "Rust K is buffer-local")

  vim.cmd.edit(T.fixtures .. "/lang/sample.cs")
  local cs = vim.api.nvim_get_current_buf()
  if vim.fn.executable("dotnet") == 1 then
    T.ok(T.wait(90000, function()
      return #vim.lsp.get_clients({ bufnr = cs, name = "roslyn" }) > 0
    end), "roslyn attached")
    T.check_maps({ { "n", "<leader>cs" } })
  else
    T.ok(package.loaded["roslyn"] == nil, "roslyn.nvim inactive without dotnet")
    T.eq(vim.v.errmsg, "", "no error opening .cs without dotnet")
  end
end)
