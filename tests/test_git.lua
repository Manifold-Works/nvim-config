local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("git", function()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local function git(...)
    return vim.system(vim.list_extend({ "git", "-C", dir }, { ... }), { text = true }):wait()
  end
  git("init", "-q", "-b", "main")
  git("config", "user.email", "test@example.com")
  git("config", "user.name", "test")
  vim.fn.writefile({ "one", "two", "three", "four", "five", "six", "seven" }, dir .. "/a.txt")
  git("add", ".")
  git("commit", "-qm", "init")
  vim.fn.writefile({ "one", "TWO", "three", "four", "five", "six", "SEVEN" }, dir .. "/a.txt")

  vim.cmd.cd(dir)
  vim.cmd.edit(dir .. "/a.txt")
  T.ok(T.wait(15000, function()
    return vim.b.gitsigns_status_dict ~= nil
  end), "gitsigns attached")
  T.ok(T.wait(15000, function()
    return #(require("gitsigns").get_hunks() or {}) == 2
  end), "two hunks detected")

  T.check_maps({
    { "n", "]h" },
    { "n", "[h" },
    { "n", "]H" },
    { "n", "[H" },
    { { "n", "x" }, "<leader>hs" },
    { { "n", "x" }, "<leader>hr" },
    { "n", "<leader>hS" },
    { "n", "<leader>hR" },
    { "n", "<leader>hp" },
    { "n", "<leader>hb" },
    { "n", "<leader>hB" },
    { "n", "<leader>hd" },
    { { "o", "x" }, "ih" },
    { "n", "<leader>gd" },
    { "n", "<leader>gD" },
    { "n", "<leader>gh" },
    { "n", "<leader>gH" },
    { "n", "<leader>gq" },
  })

  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal ]h")
  T.ok(T.wait(3000, function()
    return vim.fn.line(".") == 2
  end), "]h jumps to the first hunk")
  vim.cmd("normal ]h")
  T.ok(T.wait(3000, function()
    return vim.fn.line(".") == 7
  end), "]h jumps to the next hunk")

  -- <leader>gd is a string-rhs lazy key (its stub would only re-feed keys), so drive the command it runs
  vim.cmd("DiffviewOpen")
  T.ok(T.wait(10000, function()
    return require("diffview.lib").get_current_view() ~= nil
  end), "DiffviewOpen opens diffview")
  vim.cmd("DiffviewClose")
end)
