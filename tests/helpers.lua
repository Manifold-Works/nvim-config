-- Tiny headless test harness. Each tests/test_*.lua runs in a real nvim that loaded this config:
--   local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")
--   T.run("name", function() T.ok(cond, "message") end)
local T = { passes = 0, failures = 0 }

T.root = vim.fn.stdpath("config")
T.fixtures = T.root .. "/tests/fixtures"

local function out(s)
  io.stdout:write(s .. "\n")
end

function T.ok(cond, msg)
  if cond then
    T.passes = T.passes + 1
    out("  ok   " .. msg)
  else
    T.failures = T.failures + 1
    out("  FAIL " .. msg)
  end
end

function T.eq(got, want, msg)
  local same = vim.deep_equal(got, want)
  T.ok(same, same and msg or ("%s (got %s, want %s)"):format(msg, vim.inspect(got), vim.inspect(want)))
end

function T.wait(ms, pred)
  return vim.wait(ms, pred, 50)
end

-- maparg's dict form returns the buffer-local mapping when one exists, else the global one.
function T.has_map(mode, lhs)
  return next(vim.fn.maparg(lhs, mode, false, true)) ~= nil
end

function T.check_maps(list)
  for _, entry in ipairs(list) do
    local modes = type(entry[1]) == "table" and entry[1] or { entry[1] }
    for _, mode in ipairs(modes) do
      T.ok(T.has_map(mode, entry[2]), ("map %s %s"):format(mode, entry[2]))
    end
  end
end

function T.plugin_opts(name)
  local plugin = require("lazy.core.config").plugins[name]
  return plugin and require("lazy.core.plugin").values(plugin, "opts", false) or {}
end

function T.run(name, fn)
  out(name)
  local function body()
    -- lazy fires VeryLazy on UIEnter, which never happens headless: simulate the UI attaching.
    if package.loaded["lazy"] and not vim.g.did_very_lazy then
      vim.api.nvim_exec_autocmds("UIEnter", { modeline = false })
    end
    T.wait(15000, function()
      return vim.g.did_very_lazy or package.loaded["lazy"] == nil
    end)
    local ok, err = xpcall(fn, debug.traceback)
    if not ok then
      T.ok(false, "error: " .. tostring(err))
    end
    out(("%d passed, %d failed"):format(T.passes, T.failures))
    vim.cmd(T.failures == 0 and "qa!" or "cquit 1")
  end
  if vim.v.vim_did_enter == 1 then
    vim.schedule(body)
  else
    vim.api.nvim_create_autocmd("VimEnter", {
      once = true,
      callback = function()
        vim.schedule(body)
      end,
    })
  end
end

return T
