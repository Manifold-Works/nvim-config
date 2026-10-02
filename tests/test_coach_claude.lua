local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("coach.claude", function()
  local claude = require("coach.claude")
  local id = "11111111-1111-4111-8111-111111111111"

  -- argv
  local args = claude.args({ session_id = id, first = true, schema = { type = "object" } })
  local s = table.concat(args, " ")
  T.eq({ args[1], args[2] }, { "claude", "-p" }, "print mode")
  T.ok(s:find("--session-id " .. id, 1, true) ~= nil, "first call creates the session")
  T.ok(s:find('--json-schema {"type":"object"}', 1, true) ~= nil, "schema passed as JSON")
  T.ok(s:find("--model sonnet", 1, true) ~= nil, "default model")
  T.ok(
    vim.tbl_contains(args, "--strict-mcp-config") and vim.tbl_contains(args, "--disable-slash-commands"),
    "isolation flags"
  )
  T.ok(vim.tbl_contains(args, require("coach.prompts").system), "system prompt")
  T.eq({ args[#args - 1], args[#args] }, { "--tools", "" }, "tools disabled, last (prompt goes on stdin)")
  args = claude.args({ session_id = id })
  T.ok(
    table.concat(args, " "):find("--resume " .. id, 1, true) and not vim.tbl_contains(args, "--json-schema"),
    "later calls resume"
  )
  claude.config.model = false
  T.ok(not vim.tbl_contains(claude.args({ session_id = id }), "--model"), "model=false uses Claude Code's default")
  claude.config.model = "sonnet"

  -- envelope parsing
  local res, err =
    claude.parse('{"type":"result","subtype":"success","is_error":false,"result":"hi","structured_output":{"a":1}}')
  T.eq({ res, err }, { { text = "hi", structured = { a = 1 } } }, "success with structured output")
  res = claude.parse('{"subtype":"success","is_error":false,"result":"hi","structured_output":null}')
  T.eq(res, { text = "hi" }, "null structured output is nil")
  res, err = claude.parse('{"subtype":"error_during_execution","is_error":true,"result":"rate limited"}')
  T.eq({ res, err }, { nil, "rate limited" }, "is_error surfaces the message")
  res, err = claude.parse("not json")
  T.eq({ res, err }, { nil, "unreadable reply from claude" }, "garbage")

  -- real processes through a fake CLI
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local function fake(lines)
    local path = dir .. "/fake-claude-" .. tostring(vim.uv.hrtime())
    vim.fn.writefile(vim.list_extend({ "#!/bin/sh" }, lines), path)
    vim.fn.setfperm(path, "rwxr-xr-x")
    claude.config.cmd = path
  end
  local busy_seen = {}
  claude.on_busy = function(b)
    table.insert(busy_seen, b)
  end
  local function call(prompt)
    local got
    local started = claude.request({ session_id = id, prompt = prompt, cwd = dir }, function(e, r)
      got = { err = e, res = r }
    end)
    return started,
      function()
        T.wait(5000, function()
          return got ~= nil
        end)
        return got
      end
  end

  fake({ 'cat > "' .. dir .. '/stdin.txt"', [[printf '%s' '{"subtype":"success","is_error":false,"result":"hello"}']] })
  local started, wait = call("[ask]\n\nwhy?")
  T.ok(started, "request started")
  T.ok(claude.busy, "busy while running")
  T.eq(select(1, call("again")), false, "second request while busy is refused")
  local got = wait()
  T.eq(got, { res = { text = "hello" } }, "reply delivered")
  T.eq(vim.fn.readfile(dir .. "/stdin.txt"), { "[ask]", "", "why?" }, "prompt sent on stdin")
  T.eq({ claude.busy, busy_seen }, { false, { true, false } }, "busy cleared and hook told")

  fake({ "cat > /dev/null", "echo 'No conversation found' >&2", "exit 1" })
  started, wait = call("x")
  T.eq(wait().err, "No conversation found", "stderr tail on failure")

  claude.config.cmd = "no-such-claude-binary"
  T.eq(select(1, call("x")), false, "missing CLI refused")
  claude.config.cmd = "claude"
end)
