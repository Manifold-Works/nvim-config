-- Coach windows: the attempt tab (problem over notes on the left, solution on the right) and the
-- test results float.
local M = {}

local ns = vim.api.nvim_create_namespace("coach")

--- Open the attempt tab. Returns { tab, problem_win, solution_win, notes_win }.
function M.layout(a)
  local attempt = require("coach.attempt")
  vim.cmd.tabedit(vim.fn.fnameescape(attempt.path(a, "problem")))
  local problem_win = vim.api.nvim_get_current_win()
  vim.cmd("botright vsplit " .. vim.fn.fnameescape(attempt.path(a, "solution")))
  local solution_win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_width(solution_win, math.floor(vim.o.columns * 0.55))
  vim.api.nvim_set_current_win(problem_win)
  vim.cmd("belowright split " .. vim.fn.fnameescape(attempt.path(a, "notes")))
  local notes_win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_height(notes_win, math.max(8, math.floor(vim.o.lines * 0.35)))
  vim.api.nvim_set_current_win(solution_win)
  return {
    tab = vim.api.nvim_get_current_tabpage(),
    problem_win = problem_win,
    solution_win = solution_win,
    notes_win = notes_win,
  }
end

local function write(buf)
  -- noautocmd: no format-on-save rewriting coach-written files
  vim.api.nvim_buf_call(buf, function()
    vim.cmd("silent noautocmd write")
  end)
end

--- Replace a file's contents (and its buffer's) and write it.
function M.set_file(path, text)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split((text:gsub("\n+$", "")), "\n"))
  write(buf)
  return buf
end

--- A file's current text; a modified buffer is saved first so tests and Claude see the edits.
function M.read(path)
  local buf = vim.fn.bufadd(path)
  if vim.api.nvim_buf_is_loaded(buf) then
    if vim.bo[buf].modified then
      vim.api.nvim_buf_call(buf, function()
        vim.cmd("silent write")
      end)
    end
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  end
  return vim.fn.filereadable(path) == 1 and table.concat(vim.fn.readfile(path), "\n") or ""
end

--- Append a section to notes.md and scroll the notes window to it.
function M.note(a, title, body)
  local buf = vim.fn.bufadd(require("coach.attempt").path(a, "notes"))
  vim.fn.bufload(buf)
  local lines = { "## " .. title, "" }
  vim.list_extend(lines, vim.split(vim.trim(body or ""), "\n"))
  table.insert(lines, "")
  local count = vim.api.nvim_buf_line_count(buf)
  local empty = count == 1 and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
  vim.api.nvim_buf_set_lines(buf, empty and 0 or -1, -1, false, lines)
  write(buf)
  local win = a.ui and a.ui.notes_win
  local shown = win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf
  if shown then
    vim.api.nvim_win_set_cursor(win, { empty and 1 or count + 1, 0 })
    vim.api.nvim_win_call(win, function()
      vim.cmd("normal! zt")
    end)
  end
  if not shown or vim.api.nvim_win_get_tabpage(win) ~= vim.api.nvim_get_current_tabpage() then
    -- the notes window is closed or in another tab: show the reply anyway
    vim.notify(("Coach: %s\n\n%s"):format(title, vim.trim(body or "")), vim.log.levels.INFO)
  end
end

local MARKS = { ["✓"] = "DiagnosticOk", ["✗"] = "DiagnosticError", ["⚠"] = "DiagnosticWarn" }

--- Float with test results (a runner result); q or <Esc> closes it.
function M.results(r, title)
  local lines = {}
  if r.total > 0 then
    table.insert(lines, ("%d/%d passed"):format(r.passed, r.total))
  end
  if r.error then
    table.insert(lines, "⚠ " .. r.error)
  end
  for _, t in ipairs(r.tests) do
    table.insert(lines, (t.ok and "✓ " or "✗ ") .. t.name .. (t.detail and ("  " .. t.detail) or ""))
  end
  if r.total == 0 and (r.output or "") ~= "" then
    table.insert(lines, "")
    vim.list_extend(lines, vim.split(vim.trim(r.output), "\n"))
  end
  local width = 30
  for _, l in ipairs(lines) do
    width = math.max(width, vim.api.nvim_strwidth(l) + 2)
  end
  width = math.min(width, vim.o.columns - 4)
  local height = math.max(1, math.min(#lines, vim.o.lines - 6))
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for i, l in ipairs(lines) do
    local hl = MARKS[vim.fn.strcharpart(l, 0, 1)]
    if hl then
      vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 0, { end_col = #l, hl_group = hl })
    end
  end
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
    footer = " q closes ",
    footer_pos = "center",
  })
  for _, key in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", key, function()
      pcall(vim.api.nvim_win_close, win, true)
    end, { buffer = buf, nowait = true })
  end
  return win
end

--- Show a file in the problem window (or a new tab if that window is gone).
function M.open_side(a, path)
  local win = a.ui and a.ui.problem_win
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_call(win, function()
      vim.cmd.edit(vim.fn.fnameescape(path))
    end)
  else
    vim.cmd.tabedit(vim.fn.fnameescape(path))
  end
end

return M
