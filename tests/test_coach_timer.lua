local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("coach.timer", function()
  local timer = require("coach.timer")

  T.eq(timer.format(0), "0:00", "zero")
  T.eq(timer.format(761), "12:41", "minutes and seconds")
  T.eq(timer.format(3725), "1:02:05", "hours")
  T.eq(timer.format(-30), "-0:30", "negative")

  local c = timer.new(10)
  T.ok(not timer.running(c), "a new clock is stopped")
  T.eq(timer.elapsed(c, 500), 10, "stopped clock keeps its banked time")
  timer.start(c, 100)
  T.eq(timer.elapsed(c, 130), 40, "running clock adds time since start")
  timer.start(c, 120)
  T.eq(timer.elapsed(c, 130), 40, "start while running is a no-op")
  timer.stop(c, 130)
  T.eq(timer.elapsed(c, 999), 40, "stop banks the time")
  timer.start(c, 200)
  T.eq(timer.elapsed(c, 205), 45, "pauses are not counted")

  local base = { mode = "practice", difficulty = "medium", hints = 1, elapsed = 761 }
  T.eq({ timer.label(base) }, { "⏱ 12:41 · hints 1 · medium", false }, "practice label")
  T.eq(
    { timer.label(vim.tbl_extend("force", base, { mode = "interview", limit = 2100, hints = 0 })) },
    { "⏳ 22:19 left · hints 0 · medium", false },
    "interview countdown"
  )
  T.eq(
    { timer.label(vim.tbl_extend("force", base, { mode = "interview", limit = 2100, elapsed = 2285 })) },
    { "⏳ 3:05 over · hints 1 · medium", true },
    "interview overtime"
  )
  T.eq(
    timer.label(vim.tbl_extend("force", base, { paused = true })),
    "⏱ 12:41 · hints 1 · medium · paused",
    "paused"
  )
  T.eq(
    timer.label(vim.tbl_extend("force", base, { paused = true, status = "submitted", busy = true })),
    "⏱ 12:41 · hints 1 · medium · submitted · Claude…",
    "submitted wins over paused; busy shown"
  )
end)
