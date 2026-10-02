local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("coach.prompts", function()
  local prompts = require("coach.prompts")
  local py = require("coach.langs").get("python")
  local function has(s, sub, msg)
    T.ok(s:find(sub, 1, true) ~= nil, msg .. " (" .. sub .. ")")
  end

  for _, tag in ipairs({ "[setup]", "[hint N]", "[ask]", "[improve N]", "[solutions]", "[review]", "[review interview]" }) do
    has(prompts.system, tag, "system prompt explains")
  end

  local p, schema = prompts.setup({ lang = py, problem = "Add two numbers." })
  T.ok(vim.startswith(p, "[setup]"), "setup tag first")
  has(p, "Add two numbers.", "pasted problem included")
  has(p, "solution.py", "solution file named")
  has(p, "test_coach.py", "harness file named")
  has(p, "PASS <name>", "protocol described")
  has(p, "from solution import *", "language notes included")
  T.ok(not vim.tbl_contains(schema.required, "statement"), "pasted problems need no statement")
  T.ok(pcall(vim.json.encode, schema), "schema encodes")

  p, schema = prompts.setup({ lang = py, description = "medium sliding window" })
  has(p, "medium sliding window", "description included")
  T.ok(vim.tbl_contains(schema.required, "statement"), "generated problems need a statement")

  local ctx =
    { code = "def add(a, b):\n    pass", file = "solution.py", ft = "python", elapsed = 761, tests = "0/1 passed" }
  p = prompts.hint(2, ctx)
  T.ok(vim.startswith(p, "[hint 2]"), "hint tag")
  has(p, "```python\ndef add(a, b):", "code fenced with the filetype")
  has(p, "Elapsed: 12:41", "elapsed time")
  has(p, "0/1 passed", "latest test run")
  T.ok(vim.startswith(prompts.improve(3, ctx), "[improve 3]"), "improve tag")
  T.ok(vim.startswith(prompts.solutions(ctx), "[solutions]"), "solutions tag")
  T.ok(vim.startswith(prompts.review(ctx, false), "[review]\n"), "review tag")
  T.ok(vim.startswith(prompts.review(ctx, true), "[review interview]"), "interview review tag")
  p = prompts.ask("Can the input be empty?")
  T.ok(vim.startswith(p, "[ask]") and p:find("Can the input be empty?", 1, true), "ask")
end)
