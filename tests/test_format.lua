local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")

-- open a fresh file of the given extension holding `text`, return its buffer
local function scratch(name, text)
  vim.cmd.edit(tmp .. "/" .. name)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(text, "\n"))
  return vim.api.nvim_get_current_buf()
end

local function content(buf)
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
end

local function diags(buf, pred)
  return vim.tbl_filter(pred, vim.diagnostic.get(buf))
end

T.run("format-lint", function()
  local conform = require("conform")
  local cases = {
    { "a.ts", "const a={b:1}", "const a = { b: 1 };" },
    { "a.json", '{"a":1}', '"a": 1' },
    { "a.yaml", "a:    1", "a: 1" },
    { "a.md", "#   Title", "# Title" },
    { "a.py", "x=[1,2 ,3]", "x = [1, 2, 3]" },
    { "a.go", "package main\nfunc main(){}", "func main() {}" },
    { "a.lua", "local  x=1", "local x = 1" },
    { "a.c", "int main(){return 0;}", "int main() { return 0; }" },
    { "a.sh", "if true;then echo hi;fi", "if true; then echo hi; fi" },
  }
  if vim.fn.executable("terraform") == 1 then
    table.insert(cases, { "a.tf", 'resource "a" "b" {\nx=1\n}', "  x = 1" })
  end
  for _, c in ipairs(cases) do
    local buf = scratch(c[1], c[2])
    conform.format({ bufnr = buf, timeout_ms = 10000 })
    T.ok(content(buf):find(c[3], 1, true) ~= nil, "formats " .. c[1] .. ": " .. content(buf))
  end

  -- Review Focus 5: prettier never touches Helm (Go template) buffers
  vim.cmd.edit(T.fixtures .. "/ft/chart/templates/deployment.yaml")
  local names = vim.tbl_map(function(f)
    return f.name
  end, conform.list_formatters(0))
  T.ok(not vim.tbl_contains(names, "prettierd"), "no prettierd on helm templates")

  -- format on save + the <leader>uf buffer toggle
  T.check_maps({ { { "n", "x" }, "<leader>cf" }, { "n", "<leader>uf" }, { "n", "<leader>uF" } })
  local buf = scratch("save.lua", "local  y=2")
  vim.cmd.write()
  T.eq(content(buf), "local y = 2", "formats on save")
  vim.fn.maparg("<leader>uf", "n", false, true).callback()
  T.eq(vim.b.disable_autoformat, true, "<leader>uf disables for this buffer")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "local  y=3" })
  vim.cmd.write()
  T.eq(vim.fn.readfile(tmp .. "/save.lua"), { "local  y=3" }, "no format on save while disabled")
  vim.fn.maparg("<leader>uf", "n", false, true).callback()
  vim.fn.maparg("<leader>uF", "n", false, true).callback()
  T.eq(vim.g.disable_autoformat, true, "<leader>uF disables globally")
  vim.fn.maparg("<leader>uF", "n", false, true).callback()

  -- Review Focus 4: a missing formatter never blocks a save
  if vim.fn.executable("rustfmt") == 0 then
    local rs = scratch("a.rs", "fn main(){}")
    T.ok(pcall(vim.cmd.write), "saving .rs without rustfmt succeeds")
    T.eq(vim.fn.readfile(tmp .. "/a.rs"), { "fn main(){}" }, ".rs left as typed")
    T.ok(vim.api.nvim_buf_is_valid(rs), "buffer intact")
  end

  -- Review fix: a missing formatter must not fall back to an attached LSP that needs the same tool
  -- (rust-analyzer shells out to rustfmt, terraformls to terraform) and toast an error on every save.
  local function save_notifications(file, client, tool)
    vim.cmd.edit(T.fixtures .. "/" .. file)
    local b = vim.api.nvim_get_current_buf()
    T.wait(60000, function()
      return #vim.lsp.get_clients({ bufnr = b, name = client }) > 0
    end)
    local seen, orig = {}, vim.notify
    vim.notify = function(msg)
      table.insert(seen, tostring(msg))
    end
    vim.cmd.write()
    vim.wait(2000)
    vim.notify = orig
    return vim.tbl_filter(function(m)
      return m:find(tool, 1, true) or m:find("RPC%[Error%]")
    end, seen)
  end
  if vim.fn.executable("rustfmt") == 0 then
    T.eq(save_notifications("lang/rust/src/main.rs", "rust-analyzer", "rustfmt"), {}, "rust save without rustfmt is quiet")
  end
  if vim.fn.executable("terraform") == 0 then
    T.eq(save_notifications("lang/main.tf", "terraformls", "Terraform"), {}, "terraform save without terraform is quiet")
  end

  -- Review fix: a file given on the command line is linted on open (nvim-lint loads on that very read)
  local r = vim.system({
    vim.v.progpath,
    "--headless",
    "-c",
    "doautocmd UIEnter",
    "-c",
    "lua local ns = require('lint').get_namespace('hadolint'); vim.wait(15000, function() return #vim.diagnostic.get(0, { namespace = ns }) > 0 end, 100); io.stdout:write(#vim.diagnostic.get(0, { namespace = ns }))",
    "-c",
    "qa!",
    T.fixtures .. "/lang/Dockerfile",
  }, { text = true }):wait(60000)
  T.ok((tonumber(r.stdout) or 0) > 0, "hadolint runs on a Dockerfile opened from the command line (" .. r.stdout .. ")")

  -- linters: hadolint (nvim-lint), actionlint (nvim-lint, workflow files only), shellcheck (via bashls)
  local lint = require("lint")
  vim.cmd.edit(T.fixtures .. "/lang/Dockerfile")
  local dbuf = vim.api.nvim_get_current_buf()
  T.ok(T.wait(20000, function()
    return #vim.diagnostic.get(dbuf, { namespace = lint.get_namespace("hadolint") }) > 0
  end), "hadolint reports on Dockerfile")

  vim.cmd.edit(T.fixtures .. "/ft/.github/workflows/ci.yml")
  local wbuf = vim.api.nvim_get_current_buf()
  T.ok(T.wait(20000, function()
    return #vim.diagnostic.get(wbuf, { namespace = lint.get_namespace("actionlint") }) > 0
  end), "actionlint reports on workflow")

  vim.cmd.edit(T.fixtures .. "/lang/sample.sh")
  local sbuf = vim.api.nvim_get_current_buf()
  T.ok(T.wait(45000, function()
    return #diags(sbuf, function(d)
      return tostring(d.code):find("2086") ~= nil
    end) > 0
  end), "shellcheck SC2086 via bashls")
end)
