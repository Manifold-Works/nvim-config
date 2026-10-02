local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("coach.score", function()
  local score = require("coach.score")
  local function run(a)
    return score.compute(
      vim.tbl_extend("keep", a, { mode = "practice", difficulty = "medium", elapsed = 20 * 60, hints = {} })
    )
  end
  local min = 60

  T.eq(score.target("practice", "medium"), 30 * min, "practice medium target")
  T.eq(score.target("interview", "hard"), 50 * min, "interview hard limit")
  T.eq(score.target("practice", nil), 30 * min, "unknown difficulty counts as medium")

  T.eq(run({}), { total = 100, hints = 0, time = 5 }, "no runner: no correctness term, clamped to 100")
  T.eq(
    run({ hints = { { level = 1 }, { level = 2 }, { level = 3 }, { level = 4 } }, tests = { failed = 0, total = 5 } }),
    { total = 50, hints = 55, correctness = 0, time = 5 },
    "hint ladder costs 5/10/20 and stays at 20 past level 3"
  )
  T.eq(run({ mode = "interview", hints = { { level = 1 }, { level = 2 } } }).hints, 30, "interview doubles hint costs")
  T.eq(
    run({ elapsed = 10 * min, tests = { failed = 1, total = 3 } }),
    { total = 97, hints = 0, correctness = 13, time = 10 },
    "failed tests cost round(40 * failed/total)"
  )

  T.eq(run({ elapsed = 15 * min }).time, 10, "within half the target: +10")
  T.eq(run({ elapsed = 30 * min }).time, 5, "within the target: +5")
  T.eq(run({ elapsed = 45 * min }).time, 0, "within 1.5x: 0")
  T.eq(run({ elapsed = 46 * min }).time, -10, "beyond 1.5x: -10")
  T.eq(run({ mode = "interview", elapsed = 36 * min }).time, -15, "interview overtime: -15")

  local many = {}
  for _ = 1, 6 do
    table.insert(many, { level = 3 })
  end
  T.eq(run({ hints = many, tests = { failed = 2, total = 2 } }).total, 0, "clamped to 0")
end)
