local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("keyquiz", function()
  local ok, quiz = pcall(require, "keyquiz")
  T.ok(ok, "keyquiz module loads")
  if not ok then
    return
  end
  local bank = require("keyquiz.bank")

  -- judging: <leader> answers, alternates, prefixes
  local grep = { keys = { "<leader>/", "<leader>sg" }, what = "Grep", group = "find", mode = "n" }
  T.eq(quiz.judge(vim.keycode("<leader>/"), grep), "correct", "first alternate is correct")
  T.eq(quiz.judge(vim.keycode("<leader>sg"), grep), "correct", "second alternate is correct")
  T.eq(quiz.judge(vim.keycode("<leader>s"), grep), "partial", "a prefix keeps listening")
  T.eq(quiz.judge(vim.keycode("<leader>x"), grep), "wrong", "a dead end is wrong")
  T.eq(quiz.pretty(grep), "<Space>/ or <Space>sg", "answers shown as typed")

  -- the bank stays true to this config
  T.ok(#bank >= 80, "bank has a full set of questions (" .. #bank .. ")")
  local missing = {}
  for _, q in ipairs(bank) do
    local keys = type(q.keys) == "table" and q.keys or { q.keys }
    T.ok(q.what and q.group and q.mode and q.kind, "complete entry: " .. keys[1])
    for _, k in ipairs(keys) do
      T.ok(vim.keycode(k):sub(1, 1) ~= vim.keycode("<Esc>"), "answer does not start with <Esc>: " .. k)
      if q.kind == "map" and not T.has_map(q.mode, k) then
        table.insert(missing, q.mode .. " " .. k)
      end
    end
  end
  T.eq(missing, {}, "every mapped answer exists in this config")
  T.ok(vim.tbl_contains(quiz.groups(), "git"), "groups listed")

  T.ok(vim.fn.exists(":KeyQuiz") == 2, ":KeyQuiz exists")
  T.check_maps({ { "n", "<leader>sK" } })

  -- a played round: one right, one wrong, then any key closes the summary
  local state = vim.fn.tempname()
  local qs = {
    { keys = "<leader>ff", what = "Find files", group = "find", mode = "n", kind = "map" },
    { keys = "<leader>gg", what = "Open lazygit", group = "git", mode = "n", kind = "map" },
  }
  vim.api.nvim_feedkeys(vim.keycode("<leader>ffxq"), "t", false)
  local r = quiz.start({ questions = qs, fast = true, state_file = state })
  T.eq({ r.score, r.total, #r.missed, r.quit }, { 1, 2, 1, false }, "score 1/2 with one miss")
  T.eq(r.missed[1].keys, "<leader>gg", "the miss is remembered for review")
  T.eq(vim.json.decode(table.concat(vim.fn.readfile(state), "")).best, 1, "best score saved")
  -- other floats (notification toasts, sticky context) may be open; look for the quiz's own window
  T.eq(#vim.tbl_filter(function(w)
    return vim.inspect(vim.api.nvim_win_get_config(w).title or ""):find("Key Quiz") ~= nil
  end, vim.api.nvim_list_wins()), 0, "quiz window closed")

  -- <Esc> quits straight away
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "t", false)
  r = quiz.start({ questions = qs, fast = true, state_file = state })
  T.eq({ r.score, r.quit }, { 0, true }, "<Esc> quits")
end)
