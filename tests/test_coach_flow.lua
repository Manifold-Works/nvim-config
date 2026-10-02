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

  -- (end of flow sections)
end)
