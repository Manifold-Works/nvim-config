local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("ai", function()
  T.check_maps({
    { "n", "<leader>ac" },
    { "n", "<leader>af" },
    { "n", "<leader>ar" },
    { "n", "<leader>aC" },
    { "n", "<leader>am" },
    { "n", "<leader>ab" },
    { "x", "<leader>as" },
    { "n", "<leader>aa" },
    { "n", "<leader>ad" },
    { "n", "<leader>ai" },
  })

  -- claudecode: loading the plugin starts its IDE WebSocket server
  require("lazy").load({ plugins = { "claudecode.nvim" } })
  T.ok(T.wait(10000, function()
    return require("claudecode").state.server ~= nil
  end), "claudecode server running")
  T.ok(vim.fn.exists(":ClaudeCodeStatus") == 2, ":ClaudeCodeStatus exists")
  T.ok(vim.fn.exists(":ClaudeCode") == 2, ":ClaudeCode exists")

  -- <leader>as in the explorer adds the file under the cursor
  Snacks.explorer()
  local list_buf
  T.wait(10000, function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].filetype == "snacks_picker_list" then
        list_buf = b
        return true
      end
    end
    return false
  end)
  T.ok(list_buf and vim.api.nvim_buf_call(list_buf, function()
    return T.has_map("n", "<leader>as")
  end), "<leader>as mapped in explorer")
  for _, p in ipairs(Snacks.picker.get({ source = "explorer" })) do
    p:close()
  end
  require("claudecode").stop()

  -- Copilot: client attaches (sign-in not needed for that) and ghost text is enabled
  vim.cmd.edit(T.fixtures .. "/lang/sample.lua")
  local buf = vim.api.nvim_get_current_buf()
  T.ok(T.wait(30000, function()
    return #vim.lsp.get_clients({ bufnr = buf, name = "copilot" }) > 0
  end), "copilot client attached")
  T.ok(vim.lsp.inline_completion.is_enabled(), "inline completion enabled")
  T.check_maps({ { "i", "<M-]>" }, { "i", "<M-[>" } })
  local toggle = vim.fn.maparg("<leader>ai", "n", false, true).callback or function() end
  toggle()
  T.ok(not vim.lsp.inline_completion.is_enabled(), "<leader>ai turns Copilot off")
  toggle()
  T.ok(vim.lsp.inline_completion.is_enabled(), "<leader>ai turns Copilot back on")
end)
