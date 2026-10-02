local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

-- A python harness in coach's protocol: `add` is the function under test.
local HARNESS = {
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
}

T.run("coach.runner", function()
  local langs = require("coach.langs")
  local runner = require("coach.runner")

  -- languages
  local py = langs.get("python")
  T.eq({ py.solution, py.harness }, { "solution.py", "test_coach.py" }, "python files")
  T.eq(py.cmd("all"), { "python3", "test_coach.py", "all" }, "python run command")
  T.eq(langs.get("typescript").solution, "solution.ts", "typescript solution file")
  T.eq(langs.get("javascript").harness, "test_coach.mjs", "javascript uses ES modules")
  T.eq(langs.get("rust").cmd("visible")[1], "sh", "rust compiles through sh")
  local go = langs.get("go")
  T.eq({ go.ext, go.solution, go.cmd }, { "go", "solution.go", nil }, "unknown filetype: no runner")
  T.ok(vim.tbl_contains(langs.list(), "python") and vim.tbl_contains(langs.list(), "rust"), "builtins listed")
  langs.setup({
    go = {
      ext = "go",
      requires = { "go" },
      cmd = function(m)
        return { "go", "run", ".", m }
      end,
    },
  })
  T.ok(langs.get("go").cmd ~= nil and vim.tbl_contains(langs.list(), "go"), "setup adds a language")
  langs.extra = {}
  T.eq(langs.missing({ requires = { "no-such-binary-coach" } }), "no-such-binary-coach", "missing executable named")
  T.eq(langs.missing(py), nil, "python3 is present")

  -- parsing
  local r = runner.parse("noise\nPASS one\nFAIL two: expected 1, got 2\nFAIL three\n  PASS indented\n")
  T.eq({ r.passed, r.failed, r.total }, { 1, 2, 3 }, "PASS/FAIL lines counted, other lines ignored")
  T.eq(r.tests[2], { name = "two", ok = false, detail = "expected 1, got 2" }, "failure detail kept")
  T.eq(r.tests[3], { name = "three", ok = false }, "failure without detail")

  -- real runs
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(HARNESS, dir .. "/test_coach.py")
  local function run(solution, mode)
    vim.fn.writefile(solution, dir .. "/solution.py")
    local got
    runner.run(dir, py, mode, function(res)
      got = res
    end)
    T.wait(15000, function()
      return got ~= nil
    end)
    return got
  end
  local good = { "def add(a, b):", "    return a + b" }
  r = run(good, "visible")
  T.eq({ r.runnable, r.passed, r.failed, r.error }, { true, 1, 0, nil }, "visible run")
  r = run(good, "all")
  T.eq({ r.passed, r.failed }, { 2, 1 }, "all run includes hidden tests")
  T.ok(
    runner.report(r):find("2/3 passed", 1, true) and runner.report(r):find("big: expected 16, got 15", 1, true),
    "report lists failures"
  )
  r = run({ "def add(a, b) return" }, "visible")
  T.ok(
    r.runnable and r.total == 0 and r.error:find("exit 1", 1, true) and r.output:find("SyntaxError", 1, true),
    "syntax error: raw output kept"
  )
  runner.timeout = 1000
  r = run({ "def add(a, b):", "    while True: pass" }, "visible")
  runner.timeout = 10000
  T.ok(r.error and r.error:find("timed out", 1, true), "infinite loop times out")

  local got
  runner.run(dir, go, "visible", function(res)
    got = res
  end)
  T.wait(1000, function()
    return got ~= nil
  end)
  T.ok(got and got.runnable == false and got.error:find("no test runner for go", 1, true), "no runner reported")
  got = nil
  runner.run(
    dir,
    { ft = "x", harness = "test_coach.py", requires = { "no-such-binary-coach" }, cmd = py.cmd },
    "visible",
    function(res)
      got = res
    end
  )
  T.wait(1000, function()
    return got ~= nil
  end)
  T.ok(
    got and got.runnable == false and got.error:find("no-such-binary-coach not found", 1, true),
    "missing executable reported"
  )
end)
