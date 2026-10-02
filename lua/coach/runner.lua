-- Runs an attempt's test harness and reads its protocol: one `PASS <name>` or
-- `FAIL <name>: <detail>` line per test; every other line is ignored.
local M = {}

M.timeout = 10000

function M.parse(output)
  local r = { passed = 0, failed = 0, tests = {} }
  for line in (output or ""):gmatch("[^\r\n]+") do
    local name = line:match("^PASS%s+(.-)%s*$")
    local rest = line:match("^FAIL%s+(.-)%s*$")
    if name then
      r.passed = r.passed + 1
      table.insert(r.tests, { name = name, ok = true })
    elseif rest then
      local n, detail = rest:match("^(.-):%s+(.*)$")
      r.failed = r.failed + 1
      table.insert(r.tests, { name = n or rest, ok = false, detail = detail })
    end
  end
  r.total = r.passed + r.failed
  return r
end

local function unrunnable(msg)
  local r = M.parse("")
  r.runnable, r.error = false, msg
  return r
end

--- Run the harness in `dir` with mode "visible" or "all". cb(r) runs on the main loop with
--- r = parse(output) + { runnable, output, code, error }.
function M.run(dir, spec, mode, cb)
  local function done(r)
    vim.schedule(function()
      cb(r)
    end)
  end
  if not spec.cmd then
    return done(
      unrunnable(('no test runner for %s; add one with require("coach").setup({ langs = … })'):format(spec.ft))
    )
  end
  local exe = require("coach.langs").missing(spec)
  if exe then
    return done(unrunnable(exe .. " not found"))
  end
  if vim.fn.filereadable(dir .. "/" .. spec.harness) == 0 then
    return done(unrunnable("no test harness yet; run :Coach start"))
  end
  vim.system(spec.cmd(mode), { cwd = dir, text = true, timeout = M.timeout }, function(obj)
    local output = (obj.stdout or "") .. (obj.stderr or "")
    local r = M.parse(output)
    r.runnable, r.output, r.code = true, output, obj.code
    if obj.code == 124 then -- vim.system's timeout exit code
      r.error = ("timed out after %ds (infinite loop?)"):format(M.timeout / 1000)
    elseif r.total == 0 then
      r.error = obj.code ~= 0 and ("the tests did not run (exit %d)"):format(obj.code)
        or "the harness printed no PASS/FAIL lines"
    end
    done(r)
  end)
end

--- Markdown summary for notes.md and for Claude's prompts.
function M.report(r)
  local lines = {}
  if r.total > 0 then
    table.insert(lines, ("%d/%d passed"):format(r.passed, r.total))
  end
  for _, t in ipairs(r.tests) do
    if not t.ok then
      table.insert(lines, "- " .. t.name .. (t.detail and (": " .. t.detail) or ""))
    end
  end
  if r.error then
    table.insert(lines, r.error)
    if r.total == 0 and (r.output or "") ~= "" then
      table.insert(lines, "```\n" .. vim.trim(r.output):sub(-1500) .. "\n```")
    end
  end
  return table.concat(lines, "\n")
end

return M
