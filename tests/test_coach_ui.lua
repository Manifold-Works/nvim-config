local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("coach.ui", function()
  local attempt = require("coach.attempt")
  local ui = require("coach.ui")
  local a = attempt.create({ root = vim.fn.tempname(), lang = "python" })
  local function name(win)
    return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
  end

  local tabs = #vim.api.nvim_list_tabpages()
  a.ui = ui.layout(a)
  T.eq(#vim.api.nvim_list_tabpages(), tabs + 1, "a new tab")
  T.ok(vim.endswith(name(a.ui.problem_win), "/problem.md"), "problem window")
  T.ok(vim.endswith(name(a.ui.notes_win), "/notes.md"), "notes window")
  T.ok(vim.endswith(name(a.ui.solution_win), "/solution.py"), "solution window")
  T.eq(vim.api.nvim_get_current_win(), a.ui.solution_win, "focus on the solution")
  local pos = function(w)
    return vim.api.nvim_win_get_position(w)
  end
  T.ok(pos(a.ui.solution_win)[2] > pos(a.ui.problem_win)[2], "solution is right of the problem")
  T.ok(pos(a.ui.notes_win)[1] > pos(a.ui.problem_win)[1], "notes are below the problem")
  T.eq(
    vim.api.nvim_win_get_height(a.ui.solution_win) > vim.api.nvim_win_get_height(a.ui.problem_win),
    true,
    "solution is full height"
  )

  -- files and buffers
  local sol = attempt.path(a, "solution")
  ui.set_file(sol, "def f():\n    pass\n")
  T.eq(vim.fn.readfile(sol), { "def f():", "    pass" }, "set_file writes without a trailing blank line")
  T.eq(vim.api.nvim_buf_get_lines(vim.fn.bufadd(sol), 0, -1, false), { "def f():", "    pass" }, "and updates the buffer")
  vim.api.nvim_buf_set_lines(vim.fn.bufadd(sol), 0, -1, false, { "def f():", "    return 1" })
  T.eq(ui.read(sol), "def f():\n    return 1", "read sees unsaved edits")
  T.eq(vim.fn.readfile(sol), { "def f():", "    return 1" }, "read saved them")
  T.eq(ui.read(a.dir .. "/missing.txt"), "", "missing file reads as empty")

  ui.note(a, "Hint 1", "first\nline")
  ui.note(a, "Hint 2", "second\n")
  T.eq(
    vim.fn.readfile(attempt.path(a, "notes")),
    { "## Hint 1", "", "first", "line", "", "## Hint 2", "", "second", "" },
    "notes appended and saved"
  )
  T.eq(vim.api.nvim_win_get_cursor(a.ui.notes_win)[1], 6, "notes window shows the newest note")

  -- results float
  local win = ui.results({
    passed = 1,
    failed = 1,
    total = 2,
    tests = { { name = "a", ok = true }, { name = "b", ok = false, detail = "expected 1, got 2" } },
  }, "Example tests")
  T.eq(
    vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false),
    { "1/2 passed", "✓ a", "✗ b  expected 1, got 2" },
    "results listed"
  )
  T.ok(vim.inspect(vim.api.nvim_win_get_config(win).title):find("Example tests", 1, true), "titled")
  vim.api.nvim_feedkeys("q", "x", false)
  T.ok(not vim.api.nvim_win_is_valid(win), "q closes the float")
  win = ui.results({
    passed = 0,
    failed = 0,
    total = 0,
    tests = {},
    error = "the tests did not run (exit 1)",
    output = "SyntaxError: bad\n",
  }, "Example tests")
  T.eq(
    vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false),
    { "⚠ the tests did not run (exit 1)", "", "SyntaxError: bad" },
    "raw output shown when nothing ran"
  )
  vim.api.nvim_win_close(win, true)

  local sols = attempt.path(a, "solutions")
  ui.set_file(sols, "# Solutions")
  ui.open_side(a, sols)
  T.ok(vim.endswith(name(a.ui.problem_win), "/solutions.md"), "solutions open where the problem was")
end)
