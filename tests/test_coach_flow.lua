local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local HARNESS = table.concat({
  "import sys",
  "from solution import *",
  'tests = {"visible": [("one", (1, 2), 3)], "hidden": [("neg", (-1, -1), -2), ("big", (10, 5), 16)]}',
  'cases = tests["visible"] + (tests["hidden"] if sys.argv[1] == "all" else [])',
  "for name, args, want in cases:",
  "    try:",
  "        got = add(*args)",
  '        print(f"PASS {name}" if got == want else f"FAIL {name}: expected {want!r}, got {got!r}")',
  "    except Exception as e:",
  '        print(f"FAIL {name}: {type(e).__name__}: {e}")',
}, "\n")

T.run("coach flow", function()
  local coach = require("coach")
  local attempt = require("coach.attempt")
  local claude = require("coach.claude")
  local timer = require("coach.timer")
  local root = vim.fn.tempname()
  coach.setup({ root = root })

  -- stub Claude: replies keyed by the prompt's [tag]; `fail` makes the next call error
  local calls, replies, fail = {}, {}, nil
  claude.request = function(opts, cb)
    table.insert(calls, opts)
    local tag = opts.prompt:match("^%[(.-)%]")
    local err = fail
    fail = nil
    vim.schedule(function()
      cb(err, not err and (replies[tag] or { text = "reply to " .. tag }) or nil)
    end)
    return true
  end
  local SETUP = {
    text = "",
    structured = {
      title = "Add Two",
      difficulty = "easy",
      starter = "def add(a, b):\n    pass",
      harness = HARNESS,
      visible_count = 1,
      hidden_count = 2,
    },
  }
  replies.setup = SETUP
  local notes = {}
  vim.notify = function(msg)
    table.insert(notes, msg)
  end
  local function last_note()
    return notes[#notes] or ""
  end
  local function lines(path)
    return vim.fn.filereadable(path) == 1 and vim.fn.readfile(path) or {}
  end

  -- argument parsing
  T.eq(
    coach.parse_args({ "new", "rust", "--interview" }),
    { sub = "new", lang = "rust", interview = true, rest = "" },
    "new args"
  )
  T.eq(
    coach.parse_args({ "gen", "medium", "sliding", "window" }),
    { sub = "gen", interview = false, rest = "medium sliding window" },
    "gen description"
  )
  T.eq(
    coach.parse_args({ "gen", "python", "dp" }),
    { sub = "gen", lang = "python", interview = false, rest = "dp" },
    "gen with a known language"
  )

  -- guards with no attempt
  coach.start()
  T.ok(last_note():find("no active attempt", 1, true), "start needs an attempt")

  -- new: draft with a placeholder
  coach.new({ lang = "python" })
  local a = coach.current
  T.eq(a.meta.status, "draft", "new attempt is a draft")
  T.eq(lines(attempt.path(a, "problem")), { coach.PLACEHOLDER }, "placeholder in problem.md")
  T.eq(vim.api.nvim_get_current_win(), a.ui.problem_win, "focus on the problem to paste")
  T.ok(coach.winbar():find(":Coach start", 1, true), "draft winbar says what to do")
  T.ok(vim.wo[a.ui.solution_win].winbar:find("coach", 1, true), "winbar wired to coach.winbar")
  coach.start()
  T.ok(last_note():find("empty", 1, true), "start refuses an unpasted problem")

  -- a setup reply without starter/harness keeps the draft and changes session id on retry
  replies.setup = { text = "I could not do that", structured = nil }
  local problem_buf = vim.fn.bufadd(attempt.path(a, "problem"))
  vim.api.nvim_buf_set_lines(problem_buf, 0, -1, false, { "Add two numbers a and b." })
  coach.start()
  T.wait(2000, function()
    return last_note():find("setup failed", 1, true) ~= nil
  end)
  local first_id = calls[#calls].session_id
  T.eq(a.meta.status, "draft", "still a draft after a bad setup reply")
  T.ok(
    table.concat(lines(attempt.path(a, "notes")), "\n"):find("I could not do that", 1, true),
    "raw reply kept in notes"
  )

  replies.setup = SETUP
  coach.start()
  T.wait(5000, function()
    return a.meta.status == "solving"
  end)
  local setup_call = calls[#calls]
  T.ok(setup_call.first and setup_call.schema and setup_call.session_id ~= first_id, "retry creates a fresh session")
  T.eq(a.meta.session_id, setup_call.session_id, "session id saved")
  T.ok(setup_call.prompt:find("Add two numbers a and b.", 1, true), "pasted problem sent (unsaved edits included)")
  T.eq(lines(attempt.path(a, "problem"))[1], "# Add Two · easy", "title header added")
  T.eq(lines(attempt.path(a, "problem"))[3], "Add two numbers a and b.", "pasted text kept verbatim")
  T.eq(lines(attempt.path(a, "solution")), { "def add(a, b):", "    pass" }, "starter written")
  T.eq(table.concat(lines(attempt.path(a, "harness")), "\n"), HARNESS, "harness written")
  T.ok(timer.running(a.clock), "timer started")
  T.ok(
    coach.winbar():find("⏱ 0:0", 1, true) and coach.winbar():find("hints 0 · easy", 1, true),
    "winbar shows the clock"
  )
  T.eq(attempt.load(a.dir).meta.status, "solving", "status saved")

  -- quitting saves elapsed time; resume continues from it
  a.clock.started = a.clock.started - 100
  vim.api.nvim_exec_autocmds("VimLeavePre", { group = "coach" })
  T.ok(attempt.load(a.dir).meta.elapsed >= 100, "elapsed saved on exit")
  coach.current = nil
  coach.resume()
  T.ok(coach.current and coach.current.dir == a.dir and coach.elapsed() >= 100, "resume continues the clock")
  T.ok(timer.running(coach.current.clock), "resumed clock runs")
  a = coach.current

  -- gen: Claude writes the statement
  replies.setup = {
    text = "",
    structured = vim.tbl_extend("force", SETUP.structured, { statement = "Given a and b, return a + b." }),
  }
  local solving = a
  coach.gen({ lang = "python", description = "easy warmup" })
  local g = coach.current
  T.ok(g ~= solving and g.dir:find("easy%-warmup"), "gen opens a new attempt")
  T.eq(g.meta.description, "easy warmup", "description kept for retries")
  T.wait(5000, function()
    return g.meta.status == "solving"
  end)
  T.ok(
    calls[#calls].prompt:find("easy warmup", 1, true) and calls[#calls].schema.properties.statement,
    "gen prompt and schema"
  )
  T.eq(
    lines(attempt.path(g, "problem")),
    { "# Add Two · easy", "", "Given a and b, return a + b." },
    "statement written"
  )
  T.ok(not timer.running(solving.clock), "opening another attempt stops the previous clock")
  replies.setup = SETUP
  coach.current = solving
  a = solving
  timer.start(a.clock)

  -- hints climb the ladder and send the current code
  local sol_path = attempt.path(a, "solution")
  coach.hint()
  T.wait(2000, function()
    return #a.meta.hints == 1
  end)
  T.ok(vim.startswith(calls[#calls].prompt, "[hint 1]") and not calls[#calls].first, "hint 1 resumes the session")
  T.ok(calls[#calls].prompt:find("def add(a, b):", 1, true), "hint sees the code")
  T.ok(table.concat(lines(attempt.path(a, "notes")), "\n"):find("## Hint 1", 1, true), "hint in notes")
  coach.hint()
  T.wait(2000, function()
    return #a.meta.hints == 2
  end)
  T.eq(a.meta.hints[2].level, 2, "second hint is level 2")

  -- a failed call costs nothing
  fail = "rate limited"
  coach.hint()
  T.wait(2000, function()
    return last_note():find("rate limited", 1, true) ~= nil
  end)
  T.eq(#a.meta.hints, 2, "failed hint not counted")

  coach.ask("Can the inputs be negative?")
  T.wait(2000, function()
    return table.concat(lines(attempt.path(a, "notes")), "\n"):find("Q: Can the inputs be negative?", 1, true) ~= nil
  end)
  T.ok(vim.startswith(calls[#calls].prompt, "[ask]"), "ask tag")
  T.eq(#a.meta.hints, 2, "asking is free")

  -- phase guard
  coach.menu()
  T.ok(last_note():find("submit first", 1, true), "the after-submit menu needs a submit")

  -- run uses unsaved edits; only the example tests
  vim.api.nvim_buf_set_lines(vim.fn.bufadd(sol_path), 0, -1, false, { "def add(a, b):", "    return a + b" })
  coach.run()
  T.wait(10000, function()
    return (a.meta.last_run or ""):find("passed", 1, true) ~= nil
  end)
  T.eq(a.meta.last_run, "1/1 passed", "examples pass")
  local float = vim.api.nvim_get_current_win()
  T.ok(vim.inspect(vim.api.nvim_win_get_config(float).title):find("Example tests", 1, true), "results float shown")
  vim.api.nvim_win_close(float, true)

  -- pause toggles
  coach.pause()
  T.ok(not timer.running(a.clock), "paused")
  coach.pause()
  T.ok(timer.running(a.clock), "resumed")

  -- submit: all tests, score, menu
  local menu
  vim.ui.select = function(items, _, _)
    menu = items
  end
  coach.submit()
  T.wait(10000, function()
    return a.meta.status == "submitted"
  end)
  T.eq(a.meta.tests, { passed = 2, failed = 1, total = 3 }, "hidden tests ran")
  -- 100 - (5 + 10) hints - round(40/3) + 10 (fast) = 82
  T.eq(a.meta.score, 82, "score")
  T.ok(not timer.running(a.clock), "clock stopped")
  T.ok(coach.winbar():find("submitted", 1, true), "winbar says submitted")
  T.eq(#menu, 4, "after-submit menu offered")
  T.ok(table.concat(lines(attempt.path(a, "notes")), "\n"):find("score 82", 1, true), "summary in notes")
  T.eq(attempt.load(a.dir).meta.score, 82, "score saved")
  coach.hint()
  T.ok(last_note():find("already submitted", 1, true), ":Hint after submit points to :CoachImprove")

  -- resubmitting is a revision: score unchanged
  vim.api.nvim_buf_set_lines(
    vim.fn.bufadd(sol_path),
    0,
    -1,
    false,
    { "def add(a, b):", "    return a + b + (1 if a == 10 else 0)" }
  )
  coach.submit()
  T.wait(10000, function()
    return #a.meta.revisions == 1
  end)
  T.eq(
    { a.meta.revisions[1].tests, a.meta.score },
    { { passed = 3, failed = 0, total = 3 }, 82 },
    "revision recorded, score kept"
  )
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(w).relative ~= "" then
      pcall(vim.api.nvim_win_close, w, true)
    end
  end

  -- interview mode: no runs or pauses before submit; a broken solution costs full correctness
  coach.new({ lang = "python", interview = true })
  local iv = coach.current
  vim.api.nvim_buf_set_lines(vim.fn.bufadd(attempt.path(iv, "problem")), 0, -1, false, { "Add two numbers." })
  coach.start()
  T.wait(5000, function()
    return iv.meta.status == "solving"
  end)
  local left = coach.winbar():match("⏳ (%d+:%d+) left")
  T.ok(
    left == "20:00" or (left or ""):find("^19:5") ~= nil,
    "interview countdown from 20 min (easy): " .. tostring(left)
  )
  coach.run()
  T.ok(last_note():find("interview mode", 1, true), "no runs in interview mode")
  coach.pause()
  T.ok(last_note():find("no pausing", 1, true), "no pause in interview mode")
  vim.api.nvim_buf_set_lines(vim.fn.bufadd(attempt.path(iv, "solution")), 0, -1, false, { "def add(a, b) return" })
  coach.submit()
  T.wait(10000, function()
    return iv.meta.status == "submitted"
  end)
  T.eq(iv.meta.tests, { passed = 0, failed = 3, total = 3 }, "crash fails every test setup promised")
  T.eq(iv.meta.score, 100 - 40 + 10, "full correctness penalty")
  coach.current = a

  -- after submit
  coach.improve()
  T.wait(2000, function()
    return a.meta.improve_level == 1
  end)
  T.ok(vim.startswith(calls[#calls].prompt, "[improve 1]"), "improvement ladder starts at 1")
  T.ok(table.concat(lines(attempt.path(a, "notes")), "\n"):find("## Improvement hint 1", 1, true), "in notes")
  T.eq(a.meta.score, 82, "improvement hints are free")

  replies.solutions = { text = "# Solutions\n\n## Hash map" }
  coach.solutions()
  T.wait(2000, function()
    return vim.fn.filereadable(attempt.path(a, "solutions")) == 1
  end)
  T.eq(lines(attempt.path(a, "solutions")), { "# Solutions", "", "## Hash map" }, "solutions.md written")
  T.ok(
    vim.endswith(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(a.ui.problem_win)), "/solutions.md"),
    "and shown"
  )

  coach.review()
  T.wait(2000, function()
    return table.concat(lines(attempt.path(a, "notes")), "\n"):find("## Review", 1, true) ~= nil
  end)
  T.ok(vim.startswith(calls[#calls].prompt, "[review]\n"), "practice review tag")
  coach.current = iv
  coach.review()
  T.wait(2000, function()
    return table.concat(lines(attempt.path(iv, "notes")), "\n"):find("## Interview feedback", 1, true) ~= nil
  end)
  T.ok(vim.startswith(calls[#calls].prompt, "[review interview]"), "interview review tag")
  coach.current = a

  T.eq(coach.discuss_cmd(a), "ClaudeCode --resume " .. a.meta.session_id, "discuss resumes the attempt's session")
  coach.current = g -- still solving
  coach.discuss()
  T.ok(last_note():find("submit first", 1, true), "no discussing before submit")
  coach.improve()
  T.ok(last_note():find("submit first", 1, true), "no improvement hints before submit")
  coach.current = a

  -- (end of flow sections)
end)
