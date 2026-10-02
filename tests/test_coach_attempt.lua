local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("coach.attempt", function()
  local attempt = require("coach.attempt")

  T.eq(attempt.slug("Medium: Sliding Window!"), "medium-sliding-window", "slug")
  T.eq(attempt.slug(""), "problem", "empty slug")
  T.eq(attempt.slug(nil), "problem", "nil slug")
  local long = attempt.slug(string.rep("abc ", 20))
  T.ok(#long <= 40 and not long:find("-$"), "long slugs are cut without a trailing dash: " .. long)

  local id = attempt.uuid()
  T.ok(
    id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-4%x%x%x%-[89ab]%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") ~= nil,
    "v4 uuid " .. id
  )
  T.ok(attempt.uuid() ~= id, "uuids differ")

  local root = vim.fn.tempname()
  local a = attempt.create({ root = root, lang = "python", name = "Two Sum" })
  T.ok(vim.fn.isdirectory(a.dir) == 1 and a.dir:find("%d%d%d%d%-%d%d%-%d%d%-%d%d%d%d%-two%-sum$"), "folder " .. a.dir)
  T.eq(
    { a.meta.lang, a.meta.mode, a.meta.status, a.meta.elapsed, a.meta.improve_level },
    { "python", "practice", "draft", 0, 0 },
    "defaults"
  )
  T.eq(attempt.load(a.dir).meta, a.meta, "meta round-trips")
  T.ok(vim.endswith(attempt.path(a, "solution"), "/solution.py"), "solution path")
  T.ok(vim.endswith(attempt.path(a, "harness"), "/test_coach.py"), "harness path")
  T.ok(vim.endswith(attempt.path(a, "notes"), "/notes.md"), "notes path")

  local b = attempt.create({ root = root, lang = "rust", name = "Two Sum", mode = "interview" })
  T.ok(b.dir ~= a.dir and b.dir:find("%-2$"), "same minute and name gets a suffix")
  b.meta.status = "solving"
  attempt.save(b)
  a.meta.status = "submitted"
  attempt.save(a)
  T.eq(attempt.latest_unfinished(root).dir, b.dir, "latest unfinished found")
  b.meta.status = "submitted"
  attempt.save(b)
  T.eq(attempt.latest_unfinished(root), nil, "nothing unfinished")
  T.eq(attempt.load(root .. "/nope"), nil, "missing folder loads as nil")
end)
