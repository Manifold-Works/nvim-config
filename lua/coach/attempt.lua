-- Attempt folders: stdpath("data")/coach/<YYYY-MM-DD-HHMM>-<slug>/ holding problem.md, the
-- solution, the test harness, notes.md (the coach's replies), solutions.md and meta.json.
local M = {}

M.root = vim.fn.stdpath("data") .. "/coach"

function M.slug(s)
  s = (s or ""):lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  s = s:sub(1, 40):gsub("%-+$", "")
  return s ~= "" and s or "problem"
end

--- Random version-4 UUID (Claude session ids must be UUIDs).
function M.uuid()
  local b = { vim.uv.random(16):byte(1, 16) }
  b[7] = bit.bor(bit.band(b[7], 0x0f), 0x40)
  b[9] = bit.bor(bit.band(b[9], 0x3f), 0x80)
  local h = vim.tbl_map(function(x)
    return ("%02x"):format(x)
  end, b)
  return table.concat(h, "", 1, 4)
    .. "-"
    .. table.concat(h, "", 5, 6)
    .. "-"
    .. table.concat(h, "", 7, 8)
    .. "-"
    .. table.concat(h, "", 9, 10)
    .. "-"
    .. table.concat(h, "", 11, 16)
end

--- New attempt folder. opts: { root, lang, mode = "practice"|"interview", name (for the slug) }.
function M.create(opts)
  local base = (opts.root or M.root) .. "/" .. os.date("%Y-%m-%d-%H%M") .. "-" .. M.slug(opts.name)
  local dir, n = base, 1
  while vim.fn.isdirectory(dir) == 1 do
    n = n + 1
    dir = base .. "-" .. n
  end
  vim.fn.mkdir(dir, "p")
  local a = {
    dir = dir,
    meta = {
      session_id = M.uuid(),
      lang = opts.lang,
      mode = opts.mode or "practice",
      status = "draft",
      elapsed = 0,
      hints = {},
      improve_level = 0,
      revisions = {},
      created = os.date("%Y-%m-%d %H:%M"),
    },
  }
  M.save(a)
  return a
end

function M.save(a)
  vim.fn.writefile({ vim.json.encode(a.meta) }, a.dir .. "/meta.json")
end

function M.load(dir)
  local ok, meta = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(dir .. "/meta.json"), "\n"))
  end)
  if ok and type(meta) == "table" then
    return { dir = dir, meta = meta }
  end
end

--- The newest attempt that has not been submitted.
function M.latest_unfinished(root)
  local dirs = vim.fn.glob((root or M.root) .. "/*", false, true)
  table.sort(dirs, function(x, y)
    return x > y
  end)
  for _, dir in ipairs(dirs) do
    local a = M.load(dir)
    if a and a.meta.status ~= "submitted" then
      return a
    end
  end
end

--- Path of one of the attempt's files.
function M.path(a, what)
  local spec = require("coach.langs").get(a.meta.lang)
  local names = {
    problem = "problem.md",
    notes = "notes.md",
    solutions = "solutions.md",
    solution = spec.solution,
    harness = spec.harness,
  }
  return a.dir .. "/" .. names[what]
end

return M
