-- Attempt clock: seconds banked across pauses, plus the winbar text. Pure apart from M.now.
local M = {}

M.now = os.time

function M.new(elapsed)
  return { banked = elapsed or 0, started = nil }
end

function M.running(c)
  return c.started ~= nil
end

function M.start(c, now)
  if not c.started then
    c.started = now or M.now()
  end
end

function M.stop(c, now)
  if c.started then
    c.banked = c.banked + (now or M.now()) - c.started
    c.started = nil
  end
end

function M.elapsed(c, now)
  return c.banked + (c.started and (now or M.now()) - c.started or 0)
end

--- 761 -> "12:41", 3725 -> "1:02:05", -30 -> "-0:30".
function M.format(s)
  local sign = s < 0 and "-" or ""
  s = math.abs(math.floor(s))
  local h, m, sec = math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60
  if h > 0 then
    return ("%s%d:%02d:%02d"):format(sign, h, m, sec)
  end
  return ("%s%d:%02d"):format(sign, m, sec)
end

--- Winbar text. info: { mode, difficulty, hints (count), elapsed, limit (s, interview only),
--- paused, busy, status }. Returns text, over (interview countdown ran out).
function M.label(info)
  local parts, over = {}, false
  if info.mode == "interview" and info.limit then
    local left = info.limit - info.elapsed
    over = left < 0
    table.insert(parts, over and ("⏳ %s over"):format(M.format(-left)) or ("⏳ %s left"):format(M.format(left)))
  else
    table.insert(parts, "⏱ " .. M.format(info.elapsed))
  end
  table.insert(parts, ("hints %d"):format(info.hints))
  if info.difficulty then
    table.insert(parts, info.difficulty)
  end
  if info.status == "submitted" then
    table.insert(parts, "submitted")
  elseif info.paused then
    table.insert(parts, "paused")
  end
  if info.busy then
    table.insert(parts, "Claude…")
  end
  return table.concat(parts, " · "), over
end

return M
