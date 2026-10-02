-- Scoring for a coach attempt (docs/superpowers/specs/2026-10-02-coach-design.md, "Scoring").
local M = {}

M.HINT_COST = { 5, 10, 20 }
-- Minutes per difficulty: practice targets, and the interview countdown limits.
M.TARGET = {
  practice = { easy = 15, medium = 30, hard = 45 },
  interview = { easy = 20, medium = 35, hard = 50 },
}

--- Target (practice) or limit (interview) in seconds; an unknown difficulty counts as medium.
function M.target(mode, difficulty)
  local t = M.TARGET[mode] or M.TARGET.practice
  return (t[difficulty] or t.medium) * 60
end

function M.hint_cost(level, mode)
  return M.HINT_COST[math.min(level, #M.HINT_COST)] * (mode == "interview" and 2 or 1)
end

--- a: { mode, difficulty, elapsed (s), hints = { { level } }, tests = { failed, total } | nil }.
--- Returns { total, hints, correctness (nil when the tests could not run), time }.
function M.compute(a)
  local hints = 0
  for _, h in ipairs(a.hints or {}) do
    hints = hints + M.hint_cost(h.level, a.mode)
  end
  local correctness
  if a.tests and a.tests.total > 0 then
    correctness = math.floor(40 * a.tests.failed / a.tests.total + 0.5)
  end
  local target, t = M.target(a.mode, a.difficulty), a.elapsed or 0
  local time
  if t <= target / 2 then
    time = 10
  elseif t <= target then
    time = 5
  elseif a.mode == "interview" then
    time = -15
  elseif t <= target * 1.5 then
    time = 0
  else
    time = -10
  end
  local total = math.max(0, math.min(100, 100 - hints - (correctness or 0) + time))
  return { total = total, hints = hints, correctness = correctness, time = time }
end

return M
