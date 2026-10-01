-- KeyQuiz: a small game for learning this config's keymaps (:KeyQuiz [group], <leader>sK).
-- A floating window names an action; you press its keys. Keys are only read, never executed.
local M = {}

M.state_file = vim.fn.stdpath("data") .. "/keyquiz.json"

local MODES = { n = "", x = "in visual mode", o = "after an operator", i = "in insert mode" }
local ESC = vim.keycode("<Esc>")
local ns = vim.api.nvim_create_namespace("keyquiz")

local function list(keys)
  return type(keys) == "table" and keys or { keys }
end

--- "correct" when `typed` (raw keys) is one of the answers, "partial" while it is still the start
--- of one, otherwise "wrong".
function M.judge(typed, q)
  local partial = false
  for _, k in ipairs(list(q.keys)) do
    local answer = vim.keycode(k)
    if typed == answer then
      return "correct"
    end
    if answer:sub(1, #typed) == typed then
      partial = true
    end
  end
  return partial and "partial" or "wrong"
end

--- The answers as they are typed, e.g. "<Space>/ or <Space>sg".
function M.pretty(q)
  return table.concat(
    vim.tbl_map(function(k)
      return vim.fn.keytrans(vim.keycode(k))
    end, list(q.keys)),
    " or "
  )
end

function M.groups()
  local seen, out = {}, {}
  for _, q in ipairs(require("keyquiz.bank")) do
    if not seen[q.group] then
      seen[q.group] = true
      table.insert(out, q.group)
    end
  end
  return out
end

local function pick(n, group)
  local pool = vim.tbl_filter(function(q)
    return not group or q.group == group
  end, require("keyquiz.bank"))
  for i = #pool, 2, -1 do
    local j = math.random(i)
    pool[i], pool[j] = pool[j], pool[i]
  end
  return vim.list_slice(pool, 1, math.min(n, #pool))
end

local function load_best(file)
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(file), ""))
  end)
  return ok and type(data) == "table" and tonumber(data.best) or 0
end

-- Window -------------------------------------------------------------------

local WIDTH = 64

local function open_window(height)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = WIDTH,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - WIDTH) / 2),
    style = "minimal",
    border = "rounded",
    title = " Key Quiz ",
    title_pos = "center",
    footer = " <Space> is leader · <Esc> quits ",
    footer_pos = "center",
  })
  vim.wo[win].winhighlight = "Normal:NormalFloat"
  return buf, win
end

-- rows: list of { text, hl? }
local function draw(buf, win, rows)
  local lines = vim.tbl_map(function(r)
    return "  " .. r[1]
  end, rows)
  vim.api.nvim_win_set_height(win, #lines)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for i, r in ipairs(rows) do
    if r[2] then
      vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 0, { end_col = #lines[i], hl_group = r[2] })
    end
  end
  vim.cmd.redraw()
end

local function question_rows(q, i, total, res, typed, verdict)
  local mode = MODES[q.mode] or ""
  local rows = {
    { ("Round %d/%d   ·   %s"):format(i, total, q.group), "Comment" },
    { "" },
    { q.what .. (mode ~= "" and "  (" .. mode .. ")" or ""), "Title" },
    { "" },
    { "> " .. vim.fn.keytrans(typed), "Special" },
    { "" },
  }
  if verdict == "correct" then
    table.insert(rows, { "✓ Correct", "DiagnosticOk" })
  elseif verdict == "wrong" then
    table.insert(rows, { "✗ It's  " .. M.pretty(q), "DiagnosticError" })
  else
    table.insert(rows, { "" })
  end
  table.insert(rows, { "" })
  table.insert(rows, {
    ("Score %d   ·   Streak %d   ·   Best %d"):format(res.score, res.streak, res.best),
    "Comment",
  })
  return rows
end

local function summary_rows(res)
  local rows = {
    { ("You scored %d / %d"):format(res.score, res.total), "Title" },
    { ("Longest streak %d   ·   Best score %d"):format(res.best_streak, res.best), "Comment" },
    { "" },
  }
  if #res.missed == 0 and not res.quit then
    table.insert(rows, { "A perfect round.", "DiagnosticOk" })
  elseif #res.missed > 0 then
    table.insert(rows, { "To review:", "DiagnosticWarn" })
    for _, q in ipairs(res.missed) do
      table.insert(rows, { ("  %-14s %s"):format(M.pretty(q), q.what) })
    end
  end
  table.insert(rows, { "" })
  table.insert(rows, { "Press any key to close", "Comment" })
  return rows
end

-- Game ---------------------------------------------------------------------

--- Play a round. opts: group (string), rounds (default 10), questions (fixed list, for tests),
--- fast (no pauses), state_file. Returns { score, total, missed, quit, best, best_streak }.
function M.start(opts)
  opts = opts or {}
  local questions = opts.questions or pick(opts.rounds or 10, opts.group)
  if #questions == 0 then
    vim.notify(("KeyQuiz: no questions in group %q (try one of: %s)"):format(
      tostring(opts.group), table.concat(M.groups(), ", ")), vim.log.levels.WARN)
    return
  end
  local file = opts.state_file or M.state_file
  local res = { score = 0, total = #questions, streak = 0, best_streak = 0, missed = {}, quit = false }
  res.best = load_best(file)

  local buf, win = open_window(9)
  local ok, err = pcall(function()
    for i, q in ipairs(questions) do
      local typed, verdict = "", "partial"
      while verdict == "partial" do
        draw(buf, win, question_rows(q, i, #questions, res, typed))
        local got, c = pcall(vim.fn.getcharstr)
        if not got or c == ESC then
          res.quit = true
          return
        end
        typed = typed .. c
        verdict = M.judge(typed, q)
      end
      if verdict == "correct" then
        res.score = res.score + 1
        res.streak = res.streak + 1
        res.best_streak = math.max(res.best_streak, res.streak)
      else
        res.streak = 0
        table.insert(res.missed, q)
      end
      draw(buf, win, question_rows(q, i, #questions, res, typed, verdict))
      if not opts.fast then
        vim.wait(verdict == "correct" and 500 or 1800)
      end
    end
  end)

  if res.score > res.best then
    res.best = res.score
    pcall(vim.fn.writefile, { vim.json.encode({ best = res.best }) }, file)
  end
  if ok and (not res.quit or res.score + #res.missed > 0) then
    draw(buf, win, summary_rows(res))
    pcall(vim.fn.getcharstr)
  end
  if vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_close(win, true)
  end
  if not ok then
    error(err)
  end
  return res
end

return M
