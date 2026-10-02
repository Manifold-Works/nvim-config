-- Headless Claude Code calls for coach: one session per attempt, no tools, and none of the
-- user's plugins, hooks, MCP servers or CLAUDE.md (--setting-sources "" keeps the normal login;
-- --bare would need an API key).
local M = {}

M.config = { cmd = "claude", model = "sonnet", timeout = 180 }
M.busy = false
M.on_busy = function(_) end

--- argv for one call. opts: { session_id, first (create the session), schema (table) }.
--- The prompt goes on stdin: --tools is variadic and would swallow a trailing argument.
function M.args(opts)
  local args = {
    M.config.cmd,
    "-p",
    "--output-format",
    "json",
    "--setting-sources",
    "",
    "--strict-mcp-config",
    "--disable-slash-commands",
    "--system-prompt",
    require("coach.prompts").system,
    opts.first and "--session-id" or "--resume",
    opts.session_id,
  }
  if M.config.model then
    vim.list_extend(args, { "--model", M.config.model })
  end
  if opts.schema then
    vim.list_extend(args, { "--json-schema", vim.json.encode(opts.schema) })
  end
  vim.list_extend(args, { "--tools", "" })
  return args
end

--- Read the JSON envelope printed by `claude -p --output-format json`.
--- Returns { text, structured } or nil, err.
function M.parse(stdout)
  local ok, data = pcall(vim.json.decode, stdout or "")
  if not ok or type(data) ~= "table" then
    return nil, "unreadable reply from claude"
  end
  local text = type(data.result) == "string" and data.result or ""
  if data.is_error or data.subtype ~= "success" then
    return nil, text ~= "" and text or ("claude failed (" .. tostring(data.subtype) .. ")")
  end
  local structured = data.structured_output
  return { text = text, structured = structured ~= vim.NIL and structured or nil }
end

--- One call. opts: { session_id, first, schema, prompt, cwd }. cb(err, res) runs on the main loop.
--- Returns false (after notifying) when the call could not start.
function M.request(opts, cb)
  if M.busy then
    vim.notify("Coach: Claude is busy; wait for the current reply", vim.log.levels.WARN)
    return false
  end
  if vim.fn.executable(M.config.cmd) == 0 then
    vim.notify(
      "Coach: `" .. M.config.cmd .. "` not found; install Claude Code for hints and reviews",
      vim.log.levels.ERROR
    )
    return false
  end
  M.busy = true
  M.on_busy(true)
  vim.system(
    M.args(opts),
    { cwd = opts.cwd, stdin = opts.prompt, text = true, timeout = M.config.timeout * 1000 },
    function(obj)
      vim.schedule(function()
        M.busy = false
        M.on_busy(false)
        local res, err = M.parse(obj.stdout)
        if not res and obj.code == 124 then
          err = ("Claude timed out after %ds"):format(M.config.timeout)
        elseif not res and vim.trim(obj.stdout or "") == "" then
          local tail = vim.trim(obj.stderr or "")
          err = tail ~= "" and tail:sub(-400) or ("claude exited with code " .. obj.code)
        end
        cb(err, res)
      end)
    end
  )
  return true
end

return M
