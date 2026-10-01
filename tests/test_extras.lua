local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local function floats_or_splits()
  return #vim.api.nvim_list_wins()
end

T.run("extras", function()
  T.check_maps({
    { "n", "<leader>U" },
    { { "n", "x" }, "<leader>sR" },
    { "n", "<leader>qs" },
    { "n", "<leader>ql" },
    { "n", "<leader>qd" },
    { "n", "<leader>um" },
  })

  -- built-in undo tree
  vim.cmd.edit(T.fixtures .. "/lang/sample.lua")
  local before = floats_or_splits()
  vim.fn.maparg("<leader>U", "n", false, true).callback()
  T.ok(vim.fn.exists(":Undotree") == 2, ":Undotree available")
  T.ok(floats_or_splits() > before, "<leader>U opens the undo tree")
  vim.wait(100) -- the tree places its cursor on a scheduled tick; a person never closes it that fast
  vim.cmd.only()

  -- spell only where prose lives
  vim.cmd.enew()
  vim.bo.filetype = "gitcommit"
  T.eq(vim.wo.spell, true, "spell on in commit messages")
  vim.cmd.edit(T.fixtures .. "/ft/notes.md")
  T.eq(vim.wo.spell, true, "spell on in markdown")
  vim.cmd.edit(T.fixtures .. "/lang/sample.lua")
  T.eq(vim.wo.spell, false, "spell off in code")

  -- hex colours highlighted in any file
  vim.cmd.enew()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'local bg = "#1F1F28"' })
  vim.bo.filetype = "lua"
  T.ok(T.wait(3000, function()
    local ns = vim.api.nvim_get_namespaces()["MiniHipatterns-hex_color"]
    return ns ~= nil and #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {}) > 0
  end), "hex colour highlighted")

  -- markdown rendered in the buffer
  vim.cmd.edit(T.fixtures .. "/ft/notes.md")
  T.ok(T.wait(5000, function()
    return package.loaded["render-markdown"] ~= nil
  end), "render-markdown loads for markdown")

  -- linked editing: closing JSX/HTML tag follows the opening one, when the server offers it
  vim.cmd.edit(T.fixtures .. "/lang/sample.tsx")
  local buf = vim.api.nvim_get_current_buf()
  local attached = T.wait(45000, function()
    return #vim.lsp.get_clients({ bufnr = buf, name = "vtsls" }) > 0
  end)
  local client = vim.lsp.get_clients({ bufnr = buf, name = "vtsls" })[1]
  T.ok(attached and client:supports_method("textDocument/linkedEditingRange", buf), "vtsls offers linked editing")
  -- rename the opening tag; the closing one should follow. Headless nvim emits no CursorMoved /
  -- TextChanged on its own, so fire them as a UI would around the edit.
  local col = vim.api.nvim_get_current_line():find("<div") -- 1-based col of "<", so 0-based "d"
  vim.api.nvim_win_set_cursor(0, { 1, col })
  vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
  vim.wait(1500) -- the server answers the linked-range request for this position
  vim.api.nvim_buf_set_text(buf, 0, col, 0, col + 3, { "span" })
  vim.api.nvim_exec_autocmds("TextChanged", { buffer = buf })
  T.ok(T.wait(5000, function()
    return vim.api.nvim_get_current_line():find("</span>", 1, true) ~= nil
  end), "renaming <div> also renames </div>: " .. vim.api.nvim_get_current_line())
  vim.cmd("silent! edit!")

  -- project-wide search & replace
  vim.cmd("GrugFar")
  T.ok(T.wait(5000, function()
    return vim.bo.filetype == "grug-far"
  end), ":GrugFar opens the search & replace buffer")
  vim.cmd.close()

  -- sessions: quit in a project, reopen, restore
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "hello" }, dir .. "/a.txt")
  local function nvim(...)
    return vim.system(vim.list_extend({ vim.v.progpath, "--headless", "-c", "doautocmd UIEnter" }, { ... }),
      { cwd = dir, text = true }):wait(60000)
  end
  nvim("-c", "sleep 500m", "-c", "qa", "a.txt")
  local r = nvim("-c", "lua require('persistence').load()", "-c", "lua io.stdout:write(vim.fn.expand('%:t'))", "-c", "qa!")
  T.eq(r.stdout, "a.txt", "persistence restores the last session in a directory")
end)
