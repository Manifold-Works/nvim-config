local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("snacks", function()
  T.ok(type(Snacks) == "table", "Snacks global exists")

  T.check_maps({
    { "n", "<leader><space>" },
    { "n", "<leader>/" },
    { "n", "<leader>e" },
    { "n", "<leader>n" },
    { "n", "<leader>un" },
    { "n", "<leader>ff" },
    { "n", "<leader>fg" },
    { "n", "<leader>fr" },
    { "n", "<leader>fb" },
    { "n", "<leader>fc" },
    { "n", "<leader>fp" },
    { "n", "<leader>sg" },
    { { "n", "x" }, "<leader>sw" },
    { "n", "<leader>sb" },
    { "n", "<leader>ss" },
    { "n", "<leader>sS" },
    { "n", "<leader>sd" },
    { "n", "<leader>sD" },
    { "n", "<leader>sh" },
    { "n", "<leader>sk" },
    { "n", "<leader>sc" },
    { "n", "<leader>sm" },
    { "n", "<leader>su" },
    { "n", "<leader>sr" },
    { "n", "<leader>gg" },
    { "n", "<leader>gs" },
    { "n", "<leader>gl" },
    { "n", "<leader>gb" },
    { { "n", "x" }, "<leader>gB" },
    { "n", "<leader>bd" },
    { "n", "<leader>bo" },
    { { "n", "t" }, "<C-/>" },
    { { "n", "t" }, "<C-_>" },
    { "n", "]]" },
    { "n", "[[" },
    { "n", "<leader>ud" },
    { "n", "<leader>uh" },
    { "n", "<leader>uw" },
    { "n", "<leader>us" },
    { "n", "<leader>ul" },
    { "n", "<leader>uL" },
    { "n", "<leader>uc" },
    { "n", "<leader>uT" },
    { "n", "<leader>ub" },
    { "n", "<leader>uz" },
    { "n", "<leader>wm" },
  })

  -- Review fix: ]] / [[ are normal-mode only, so they can be typed inside terminals (Claude, shells)
  T.ok(not T.has_map("t", "]]") and not T.has_map("t", "[["), "no terminal-mode ]] / [[")

  -- toggles flip the real option
  local before = vim.wo.wrap
  vim.fn.maparg("<leader>uw", "n", false, true).callback()
  T.eq(vim.wo.wrap, not before, "<leader>uw toggles wrap")
  vim.fn.maparg("<leader>uc", "n", false, true).callback()
  T.eq(vim.wo.conceallevel, 0, "<leader>uc turns conceal off")

  -- the files picker really lists files
  local picker = Snacks.picker.files({ cwd = T.root })
  T.ok(T.wait(10000, function()
    return #picker:items() > 0
  end), "files picker finds files")
  picker:close()

  -- the explorer opens its list buffer (claudecode's <leader>as keys on this filetype in Task 10)
  Snacks.explorer()
  T.ok(T.wait(10000, function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "snacks_picker_list" then
        return true
      end
    end
    return false
  end), "explorer opens snacks_picker_list")
  for _, p in ipairs(Snacks.picker.get({ source = "explorer" })) do
    p:close()
  end
end)
