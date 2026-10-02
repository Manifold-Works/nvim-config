-- Languages coach can scaffold and test. Any other filetype works without a runner, or with one
-- added through require("coach").setup({ langs = { <ft> = { ext =, requires =, cmd = } } }).
local M = {}

M.builtin = {
  python = {
    ext = "py",
    requires = { "python3" },
    cmd = function(mode)
      return { "python3", "test_coach.py", mode }
    end,
    notes = "The harness does `from solution import *`.",
  },
  typescript = {
    ext = "ts",
    requires = { "node" },
    cmd = function(mode)
      return { "node", "test_coach.ts", mode }
    end,
    notes = 'It runs on Node with type stripping: the starter must `export` its function(s) and the harness imports them with `import { name } from "./solution.ts"`. Use only erasable TypeScript (no enums, namespaces or parameter properties).',
  },
  javascript = {
    ext = "mjs",
    requires = { "node" },
    cmd = function(mode)
      return { "node", "test_coach.mjs", mode }
    end,
    notes = 'ES modules: the starter must `export` its function(s) and the harness imports them from "./solution.mjs".',
  },
  rust = {
    ext = "rs",
    requires = { "rustc" },
    cmd = function(mode)
      return { "sh", "-c", "rustc --edition 2021 -O -o coach_bin test_coach.rs && ./coach_bin " .. mode }
    end,
    notes = "The harness is the crate root: it starts with `mod solution; use solution::*;` and its `fn main()` reads the mode from std::env::args(). Items in the starter must be `pub`. Wrap each test in std::panic::catch_unwind so a panic is one FAIL line.",
  },
}

M.extra = {}

function M.setup(langs)
  M.extra = vim.tbl_extend("force", M.extra, langs or {})
end

--- { ft, ext, solution, harness, requires, cmd?, notes? } for a filetype.
function M.get(ft)
  local spec = vim.tbl_extend("force", { requires = {} }, M.extra[ft] or M.builtin[ft] or { ext = ft }, { ft = ft })
  spec.solution = "solution." .. spec.ext
  spec.harness = "test_coach." .. spec.ext
  return spec
end

function M.list()
  local names = vim.tbl_keys(vim.tbl_extend("force", {}, M.builtin, M.extra))
  table.sort(names)
  return names
end

--- The first required executable that is not on PATH, or nil.
function M.missing(spec)
  for _, exe in ipairs(spec.requires or {}) do
    if vim.fn.executable(exe) == 0 then
      return exe
    end
  end
end

return M
