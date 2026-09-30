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
    -- snacks.notifier swallows vim.notify, so surface its warnings/errors on stderr
    "-c",
    "lua for _, n in ipairs(Snacks.notifier.get_history()) do if n.level == 'warn' or n.level == 'error' then io.stderr:write('NOTIFY ' .. n.level .. ': ' .. n.msg .. '\\n') end end",
    "-c",
    "qa!",
  }
  vim.list_extend(args, files)
  return vim.system(args, { env = env, text = true }):wait(180000)
end

-- The one expected warning: tree-sitter-cli is an owner-installed system package.
local function clean(r)
  local err = r.stderr:gsub("NOTIFY warn: tree%-sitter CLI not found[^\n]*\n?", "")
  return r.code == 0 and not err:find("E%d+:") and not err:find("Error") and not err:find("NOTIFY")
end

T.run("startup", function()
  local r = start({}, nil)
  T.ok(clean(r), "plain start is clean: " .. r.stderr)

  -- Every fixture (later tasks add more), opened with no external tools reachable at all.
  local fixtures = vim.fs.find(function()
    return true
  end, { path = T.fixtures, type = "file", limit = math.huge })
  T.ok(#fixtures >= 7, "found fixtures")
  -- Base system tools only (lazy.nvim and blink's binary check use them); every language
  -- toolchain and dev tool (go, node, tree-sitter, dotnet, cargo, terraform, ...) is absent.
  local bin = vim.fn.tempname()
  vim.fn.mkdir(bin, "p")
  for _, tool in ipairs({ "git", "curl", "sha256sum", "tar", "gzip", "sh", "bash", "env" }) do
    vim.uv.fs_symlink(vim.fn.exepath(tool), bin .. "/" .. tool)
  end
  r = start(fixtures, { PATH = bin })
  T.ok(clean(r), "base-tools-only PATH start with all fixtures is clean: " .. r.stderr)
end)
