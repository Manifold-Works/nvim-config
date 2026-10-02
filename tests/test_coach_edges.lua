local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

-- Prints the first PASS line straight away, then hangs on the hidden tests (flush so the line
-- survives the timeout kill, as Node and Rust output does).
local HANGING = table.concat({
  "import sys",
  "from solution import *",
  'print("PASS one", flush=True)',
  'if sys.argv[1] == "all":',
  "    while True: pass",
}, "\n")

T.run("coach edge cases", function()
  local coach = require("coach")
  local attempt = require("coach.attempt")
  local claude = require("coach.claude")
  local runner = require("coach.runner")
  local timer = require("coach.timer")
  coach.setup({ root = vim.fn.tempname() })

  local harness = HANGING
  claude.request = function(opts, cb)
    local tag = opts.prompt:match("^%[(.-)%]")
    vim.schedule(function()
      if tag == "setup" then
        cb(nil, {
          text = "",
          structured = {
            title = "Add Two",
            difficulty = "easy",
            starter = "def add(a, b):\n    pass",
            harness = harness,
            visible_count = 1,
            hidden_count = 2,
          },
        })
      else
        cb(nil, { text = "reply to " .. tag })
      end
    end)
    return true
  end
  local notes = {}
  vim.notify = function(msg)
    table.insert(notes, msg)
  end
  vim.ui.select = function() end
  local function started()
    coach.new({ lang = "python" })
    local a = coach.current
    vim.api.nvim_buf_set_lines(vim.fn.bufadd(attempt.path(a, "problem")), 0, -1, false, { "Add two numbers." })
    coach.start()
    T.wait(5000, function()
      return a.meta.status == "solving"
    end)
    return a
  end

  -- resuming the attempt you are in keeps its clock, state and tab
  local a = started()
  a.clock.started = a.clock.started - 1200
  local tabs = #vim.api.nvim_list_tabpages()
  coach.resume()
  T.ok(coach.current == a, "resume keeps the in-memory attempt")
  T.ok(coach.elapsed() >= 1200, "resume keeps the elapsed time: " .. coach.elapsed())
  T.ok(timer.running(a.clock), "clock still running")
  T.eq(#vim.api.nvim_list_tabpages(), tabs, "no second tab for the same attempt")

  -- double submit / pause while the submit's tests run; a run cut short fails the unreported tests
  runner.timeout = 1500
  coach.submit()
  coach.submit()
  T.ok(notes[#notes]:find("tests are running", 1, true), "second submit refused while testing")
  coach.pause()
  T.ok(notes[#notes]:find("tests are running", 1, true), "pause refused while testing")
  T.wait(10000, function()
    return a.meta.status == "submitted"
  end)
  runner.timeout = 10000
  T.ok(not timer.running(a.clock), "clock stays stopped after submit")
  T.eq(a.meta.tests, { passed = 1, failed = 2, total = 3 }, "tests that never reported count as failed")
  local submitted = vim.tbl_filter(function(l)
    return l:find("^## Submitted")
  end, vim.fn.readfile(attempt.path(a, "notes")))
  T.eq(#submitted, 1, "scored once")

  -- replies stay visible when the coach tab is gone
  harness = "print('PASS one')"
  local b = started()
  vim.cmd.tabclose()
  T.ok(not vim.api.nvim_win_is_valid(b.ui.notes_win), "coach tab closed")
  coach.hint()
  T.wait(2000, function()
    return #b.meta.hints == 1
  end)
  T.ok(notes[#notes]:find("reply to hint 1", 1, true), "hint shown in a notification: " .. notes[#notes])
end)
