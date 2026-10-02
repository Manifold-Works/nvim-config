-- Coach: practise LeetCode-style problems with Claude as the coach. Commands live in
-- plugin/coach.lua; the design is docs/superpowers/specs/2026-10-02-coach-design.md.
local attempt = require("coach.attempt")
local claude = require("coach.claude")
local langs = require("coach.langs")
local prompts = require("coach.prompts")
local runner = require("coach.runner")
local score = require("coach.score")
local timer = require("coach.timer")
local ui = require("coach.ui")

local M = {}

M.config = { root = attempt.root }
M.current = nil -- { dir, meta, ui, clock }
M.PLACEHOLDER = "<!-- Paste the problem here, then run :Coach start -->"

local function notify(msg, level)
  vim.notify("Coach: " .. msg, level or vim.log.levels.INFO)
end

local function redraw()
  vim.cmd.redrawstatus({ bang = true })
end

claude.on_busy = function()
  vim.schedule(redraw)
end

function M.setup(opts)
  opts = opts or {}
  M.config.root = opts.root or M.config.root
  for _, k in ipairs({ "model", "timeout", "cmd" }) do
    if opts[k] ~= nil then
      claude.config[k] = opts[k]
    end
  end
  langs.setup(opts.langs)
end

function M.elapsed(a)
  a = a or M.current
  return a.clock and timer.elapsed(a.clock) or a.meta.elapsed
end

local function save(a)
  a.meta.elapsed = M.elapsed(a)
  attempt.save(a)
end

-- Redraw the winbar every second while a clock runs.
local tick
local function ensure_tick()
  if tick then
    return
  end
  tick = vim.uv.new_timer()
  tick:start(
    1000,
    1000,
    vim.schedule_wrap(function()
      local a = M.current
      if a and a.clock and timer.running(a.clock) then
        redraw()
      end
    end)
  )
end

function M.winbar()
  local a = M.current
  if not a then
    return ""
  end
  local m = a.meta
  if m.status == "draft" then
    return claude.busy and " Claude is preparing the problem…" or " Paste the problem on the left, then :Coach start"
  end
  local text, over = timer.label({
    mode = m.mode,
    difficulty = m.difficulty,
    hints = #m.hints,
    elapsed = M.elapsed(a),
    limit = m.mode == "interview" and score.target("interview", m.difficulty) or nil,
    paused = not (a.clock and timer.running(a.clock)),
    busy = claude.busy,
    status = m.status,
  })
  return (over and "%#DiagnosticError#" or "") .. " " .. text:gsub("%%", "%%%%")
end

--- The current attempt when its status is one of `...`; otherwise warn with what to do instead.
local function need(...)
  local a = M.current
  if not a then
    notify("no active attempt; use :Coach new, :Coach gen or :Coach resume", vim.log.levels.WARN)
    return
  end
  if a.submitting then
    notify("tests are running for your submit; wait a moment", vim.log.levels.WARN)
    return
  end
  if vim.tbl_contains({ ... }, a.meta.status) then
    return a
  end
  local fix = {
    draft = "paste the problem and run :Coach start first",
    solving = "submit first with :CoachSubmit",
    submitted = "already submitted; :CoachImprove gives hints on improving it, :CoachRun tests changes",
  }
  notify(fix[a.meta.status], vim.log.levels.WARN)
end

local function with_lang(lang, fn)
  if lang and lang ~= "" then
    return fn(lang)
  end
  local choices = vim.list_extend(langs.list(), { "other…" })
  vim.ui.select(choices, { prompt = "Language" }, function(choice)
    if choice == "other…" then
      vim.ui.input({ prompt = "Filetype: " }, function(ft)
        if ft and vim.trim(ft) ~= "" then
          fn(vim.trim(ft))
        end
      end)
    elseif choice then
      fn(choice)
    end
  end)
end

local function open(a)
  local prev = M.current
  if prev and prev ~= a and prev.clock then
    timer.stop(prev.clock)
    save(prev)
  end
  M.current = a
  a.ui = ui.layout(a)
  vim.wo[a.ui.solution_win].winbar = "%{%v:lua.require'coach'.winbar()%}"
end

local function begin(a)
  a.meta.status = "solving"
  a.clock = timer.new(a.meta.elapsed)
  timer.start(a.clock)
  ensure_tick()
  save(a)
  redraw()
end

--- Ask Claude for the starter and harness (plus the statement when generating).
local function prepare(a, input)
  local spec = langs.get(a.meta.lang)
  local prompt, schema = prompts.setup(vim.tbl_extend("force", input, { lang = spec }))
  a.meta.session_id = attempt.uuid() -- an earlier failed try may already have used the old id
  attempt.save(a)
  claude.request(
    { session_id = a.meta.session_id, first = true, schema = schema, prompt = prompt, cwd = a.dir },
    function(err, res)
      if err then
        return notify("setup failed: " .. err .. "; retry with :Coach start", vim.log.levels.ERROR)
      end
      local s = res.structured
      if type(s) ~= "table" or type(s.starter) ~= "string" or type(s.harness) ~= "string" then
        ui.note(a, "Setup failed", res.text)
        return notify(
          "setup failed: no starter or harness in Claude's reply; retry with :Coach start",
          vim.log.levels.ERROR
        )
      end
      local body = input.description and (s.statement or "") or input.problem
      ui.set_file(attempt.path(a, "problem"), ("# %s · %s\n\n%s"):format(s.title, s.difficulty, body))
      vim.fn.writefile(vim.split(s.harness, "\n"), attempt.path(a, "harness"))
      local sol = attempt.path(a, "solution")
      if vim.trim(ui.read(sol)) == "" then
        ui.set_file(sol, s.starter)
      end
      a.meta.title, a.meta.difficulty = s.title, s.difficulty
      a.meta.visible_count, a.meta.hidden_count = s.visible_count, s.hidden_count
      begin(a)
      if a.meta.mode == "interview" then
        notify(
          ("%s: interview started, %s on the clock. No test runs before :CoachSubmit."):format(
            s.title,
            timer.format(score.target("interview", s.difficulty))
          )
        )
      else
        notify(
          ("%s: timer started. %d example tests (:CoachRun), %d hidden. :Hint when stuck."):format(
            s.title,
            s.visible_count or 0,
            s.hidden_count or 0
          )
        )
      end
    end
  )
end

--- opts: { lang, interview }. Opens an empty problem.md to paste into.
function M.new(opts)
  opts = opts or {}
  with_lang(opts.lang, function(lang)
    local a = attempt.create({
      root = M.config.root,
      lang = lang,
      mode = opts.interview and "interview" or "practice",
      name = "problem",
    })
    ui.set_file(attempt.path(a, "problem"), M.PLACEHOLDER)
    open(a)
    vim.api.nvim_set_current_win(a.ui.problem_win)
    notify("paste the problem on the left, then :Coach start")
  end)
end

function M.start()
  local a = need("draft")
  if not a then
    return
  end
  if a.meta.description then
    return prepare(a, { description = a.meta.description })
  end
  local text = vim.trim((ui.read(attempt.path(a, "problem")):gsub(vim.pesc(M.PLACEHOLDER), "")))
  if text == "" then
    return notify("problem.md is empty; paste the problem first", vim.log.levels.WARN)
  end
  prepare(a, { problem = text })
end

--- opts: { lang, interview, description }. Claude writes the problem.
function M.gen(opts)
  opts = opts or {}
  with_lang(opts.lang, function(lang)
    local function go(desc)
      local a = attempt.create({
        root = M.config.root,
        lang = lang,
        mode = opts.interview and "interview" or "practice",
        name = desc,
      })
      a.meta.description = desc
      ui.set_file(attempt.path(a, "problem"), "_Claude is writing a problem for: " .. desc .. "…_")
      open(a)
      prepare(a, { description = desc })
    end
    if opts.description and vim.trim(opts.description) ~= "" then
      return go(vim.trim(opts.description))
    end
    vim.ui.input({ prompt = "Problem (topic, difficulty or idea): " }, function(desc)
      if desc and vim.trim(desc) ~= "" then
        go(vim.trim(desc))
      end
    end)
  end)
end

function M.resume()
  local cur = M.current
  if cur and cur.clock then
    timer.stop(cur.clock) -- bank its time before reading attempts from disk
    save(cur)
  end
  local a = attempt.latest_unfinished(M.config.root)
  if not a then
    return notify("no unfinished attempt to resume", vim.log.levels.WARN)
  end
  if cur and a.dir == cur.dir then
    a = cur -- keep the live attempt: in-flight callbacks write to this table
  end
  if a.ui and vim.api.nvim_tabpage_is_valid(a.ui.tab) then
    vim.api.nvim_set_current_tabpage(a.ui.tab)
  else
    open(a)
  end
  if a.meta.status == "solving" then
    a.clock = timer.new(a.meta.elapsed)
    timer.start(a.clock)
    ensure_tick()
    notify(("resumed %s at %s"):format(a.meta.title or "attempt", timer.format(a.meta.elapsed)))
  else
    notify("resumed draft; :Coach start once the problem is pasted")
  end
end

--- :Coach arguments -> { sub, lang, interview, rest }. For `new` the first word is the language;
--- for `gen` only a known language is taken, so the rest is the description.
function M.parse_args(fargs)
  local out, rest = { sub = fargs[1], interview = false }, {}
  for i = 2, #fargs do
    local w = fargs[i]
    if w == "--interview" then
      out.interview = true
    elseif not out.lang and #rest == 0 and (out.sub == "new" or vim.tbl_contains(langs.list(), w)) then
      out.lang = w
    else
      table.insert(rest, w)
    end
  end
  out.rest = table.concat(rest, " ")
  return out
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("coach", { clear = true }),
  callback = function()
    local a = M.current
    if a and a.meta.status == "solving" then
      save(a)
    end
  end,
})

M.MENU = {
  { "Hint at improvements", "improve" },
  { "Show other solutions", "solutions" },
  { "Full review", "review" },
  { "Discuss in Claude Code", "discuss" },
}

--- What Claude sees of the attempt (the solution is saved first).
local function context(a)
  local spec = langs.get(a.meta.lang)
  return {
    code = ui.read(attempt.path(a, "solution")),
    file = spec.solution,
    ft = spec.ft,
    elapsed = M.elapsed(a),
    tests = a.meta.last_run,
  }
end

local function ask_claude(a, prompt, cb)
  claude.request({ session_id = a.meta.session_id, prompt = prompt, cwd = a.dir }, function(err, res)
    if err then
      return notify(err, vim.log.levels.ERROR)
    end
    cb(res.text)
  end)
end

function M.hint()
  local a = need("solving")
  if not a then
    return
  end
  local level = math.min(#a.meta.hints + 1, #score.HINT_COST)
  ask_claude(a, prompts.hint(level, context(a)), function(text)
    table.insert(a.meta.hints, { level = level, at = M.elapsed(a) })
    save(a)
    ui.note(a, ("Hint %d · %s"):format(level, timer.format(M.elapsed(a))), text)
    redraw()
  end)
end

function M.ask(question)
  local a = need("solving", "submitted")
  if not a then
    return
  end
  local function go(q)
    ask_claude(a, prompts.ask(q), function(text)
      ui.note(a, "Q: " .. q, text)
    end)
  end
  if question and vim.trim(question) ~= "" then
    return go(vim.trim(question))
  end
  vim.ui.input({ prompt = "Ask about the problem: " }, function(q)
    if q and vim.trim(q) ~= "" then
      go(vim.trim(q))
    end
  end)
end

function M.run()
  local a = need("solving", "submitted")
  if not a then
    return
  end
  if a.meta.mode == "interview" and a.meta.status == "solving" then
    return notify("no test runs before submit in interview mode; :CoachSubmit when ready", vim.log.levels.WARN)
  end
  ui.read(attempt.path(a, "solution")) -- saves unsaved edits
  local mode = a.meta.status == "submitted" and "all" or "visible"
  runner.run(a.dir, langs.get(a.meta.lang), mode, function(r)
    a.meta.last_run = runner.report(r)
    save(a)
    ui.results(r, mode == "all" and "All tests" or "Example tests")
  end)
end

function M.pause()
  local a = need("solving")
  if not a then
    return
  end
  if a.meta.mode == "interview" then
    return notify("no pausing in interview mode", vim.log.levels.WARN)
  end
  if timer.running(a.clock) then
    timer.stop(a.clock)
    notify("paused; :CoachPause to carry on")
  else
    timer.start(a.clock)
    notify("timer running")
  end
  save(a)
  redraw()
end

local function score_text(s, a)
  local target = timer.format(score.target(a.meta.mode, a.meta.difficulty))
  return table.concat({
    ("- hints: -%d"):format(s.hints),
    s.correctness and ("- failed tests: -%d"):format(s.correctness) or "- tests: no runner, not scored",
    ("- time: %+d (%s %s)"):format(s.time, a.meta.mode == "interview" and "limit" or "target", target),
  }, "\n")
end

--- Test counts for scoring, or nil when there is no runner. A run cut short (timeout, crash,
--- compile error) counts every test that never reported as failed.
local function tally(a, r)
  if not r.runnable then
    return nil
  end
  local expected = (a.meta.visible_count or 0) + (a.meta.hidden_count or 0)
  if not r.error and (r.code == 0 or r.total >= expected) then
    return { passed = r.passed, failed = r.failed, total = r.total }
  end
  local total = math.max(r.total, expected, r.passed + 1)
  return { passed = r.passed, failed = total - r.passed, total = total }
end

function M.submit()
  local a = need("solving", "submitted")
  if not a then
    return
  end
  ui.read(attempt.path(a, "solution"))
  local first = a.meta.status == "solving"
  if first then
    timer.stop(a.clock)
  end
  a.submitting = true
  runner.run(a.dir, langs.get(a.meta.lang), "all", function(r)
    a.submitting = nil
    a.meta.last_run = runner.report(r)
    local tests = tally(a, r)
    if not first then
      table.insert(a.meta.revisions, { tests = tests, at = os.date("%Y-%m-%d %H:%M") })
      save(a)
      ui.note(a, ("Revision %d"):format(#a.meta.revisions), a.meta.last_run)
      return ui.results(r, "All tests")
    end
    local s = score.compute({
      mode = a.meta.mode,
      difficulty = a.meta.difficulty,
      elapsed = M.elapsed(a),
      hints = a.meta.hints,
      tests = tests,
    })
    a.meta.status, a.meta.tests, a.meta.score = "submitted", tests, s.total
    save(a)
    ui.note(
      a,
      ("Submitted · %s · score %d"):format(timer.format(M.elapsed(a)), s.total),
      score_text(s, a) .. "\n\n" .. a.meta.last_run
    )
    redraw()
    M.menu()
  end)
end

function M.menu()
  local a = need("submitted")
  if not a then
    return
  end
  vim.ui.select(M.MENU, {
    prompt = ("Score %d; what next?"):format(a.meta.score or 0),
    format_item = function(item)
      return item[1]
    end,
  }, function(item)
    if item then
      M[item[2]]()
    end
  end)
end

function M.improve()
  local a = need("submitted")
  if not a then
    return
  end
  local level = math.min(a.meta.improve_level + 1, 3)
  ask_claude(a, prompts.improve(level, context(a)), function(text)
    a.meta.improve_level = level
    save(a)
    ui.note(a, ("Improvement hint %d"):format(level), text)
  end)
end

function M.solutions()
  local a = need("submitted")
  if not a then
    return
  end
  ask_claude(a, prompts.solutions(context(a)), function(text)
    local path = attempt.path(a, "solutions")
    ui.set_file(path, text)
    ui.open_side(a, path)
    notify("solutions are in solutions.md (left); :b# goes back to the problem")
  end)
end

function M.review()
  local a = need("submitted")
  if not a then
    return
  end
  local interview = a.meta.mode == "interview"
  ask_claude(a, prompts.review(context(a), interview), function(text)
    ui.note(a, interview and "Interview feedback" or "Review", text)
  end)
end

function M.discuss_cmd(a)
  return "ClaudeCode --resume " .. a.meta.session_id
end

--- Continue the attempt's Claude session in the claudecode.nvim terminal (with tools, as usual).
function M.discuss()
  local a = need("submitted")
  if not a then
    return
  end
  if vim.fn.exists(":ClaudeCode") ~= 2 then
    return notify("claudecode.nvim is not available", vim.log.levels.ERROR)
  end
  vim.cmd(M.discuss_cmd(a))
end

-- (solving and post-submit actions follow)

return M
