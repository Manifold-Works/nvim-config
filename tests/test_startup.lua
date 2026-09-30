local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

-- Start a separate nvim, open files, give LSP/treesitter a moment, quit. Anything error-shaped on
-- stderr (Vim "E123:" errors, Lua "Error" tracebacks) fails the test.
local function start(files, env)
  -- UIEnter: headless nvim never gets one, and lazy only fires VeryLazy after it.
  -- Files go on the arglist (nvim allows at most 10 -c) and each is visited so FileType fires.
  local args = {
    vim.v.progpath,
    "--headless",
    "-c",
    "doautocmd UIEnter",
    "-c",
    "lua for i = 1, vim.fn.argc() do vim.cmd('argument ' .. i) end",
    "-c",
    "sleep 3",
    "-c",
    "qa!",
  }
  vim.list_extend(args, files)
  return vim.system(args, { env = env, text = true }):wait(180000)
end

local function clean(r)
  return r.code == 0 and not r.stderr:find("E%d+:") and not r.stderr:find("Error")
end

T.run("startup", function()
  local r = start({}, nil)
  T.ok(clean(r), "plain start is clean: " .. r.stderr)

  -- Every fixture (later tasks add more), opened with no external tools reachable at all.
  local fixtures = vim.fs.find(function()
    return true
  end, { path = T.fixtures, type = "file", limit = math.huge })
  T.ok(#fixtures >= 7, "found fixtures")
  r = start(fixtures, { PATH = "/nonexistent" })
  T.ok(clean(r), "empty-PATH start with all fixtures is clean: " .. r.stderr)
end)
