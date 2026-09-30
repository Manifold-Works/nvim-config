# Neovim 0.12 Config Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the hand-written, modular "clean IDE-lite" Neovim 0.12 config described in the spec, with every behaviour pinned by a headless test.

**Architecture:** `init.lua` sets leaders and requires `config.*` (options, filetypes, keymaps, autocmds, lazy bootstrap); lazy.nvim imports one plugin spec file per concern from `lua/plugins/`. LSP uses native `vim.lsp.config`/`vim.lsp.enable` with nvim-lspconfig's server defaults, overridden in `after/lsp/<server>.lua`. Tests are plain Lua scripts under `tests/` run in a real headless Neovim that loads this config (`tests/run.sh`).

**Tech Stack:** Neovim 0.12.5, lazy.nvim, snacks.nvim, nvim-treesitter (main), mini.nvim, flash.nvim, mason.nvim v2 + mason-lspconfig v2 + mason-tool-installer, nvim-lspconfig, blink.cmp 1.x, conform.nvim, nvim-lint, gitsigns, diffview, rustaceanvim ^9, roslyn.nvim, claudecode.nvim, kanagawa, lualine, which-key.

**Spec:** `docs/superpowers/specs/2026-09-30-nvim-setup-design.md`. The keymap source of truth is the Neovim Keymap Reference doc (https://claude.ai/code/artifact/54a76e9a-393f-4e29-a7f6-780653628777); every key this plan maps comes from it.

## Global Constraints

- Target: NVIM v0.12.5 on CachyOS, running in Ghostty. The config dir is the repo root: `/home/danielr/.config/nvim`.
- Leader = `<Space>`, local leader = `\`.
- One plugin file per concern, following the spec's layout. The layout gains two additions: `lua/config/filetypes.lua`, and `after/lsp/` instead of `lsp/` (see the deviations below).
- LSP: native `vim.lsp.config` / `vim.lsp.enable`. nvim-lspconfig is used only for its `lsp/*.lua` defaults. Never call `require("lspconfig").X.setup`.
- Never enable lspconfig's `rust_analyzer` (rustaceanvim owns it) or `roslyn_ls` (roslyn.nvim owns C#).
- blink.cmp is pinned to `version = "1.*"`. Its main branch is the breaking v2 rewrite.
- Both nvim-treesitter and nvim-treesitter-textobjects use `branch = "main"`. nvim-treesitter is `lazy = false` because it does not support lazy-loading.
- Copilot is ghost text only, through native `vim.lsp.inline_completion`. It is never a blink source, and the copilot.lua/copilot.vim plugins are not used.
- Every plugin addition or change is committed together with the updated `lazy-lock.json`.
- The config must never hard-error when an external binary is missing. Missing tools degrade to a single warning or to silence.
- Commits end with:
  ```
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_017rez4FHXpGxDaNF7Y4aHAm
  ```

**Deviations from the spec, found while verifying plugin sources (2026-09-30):**

1. **tree-sitter CLI install method.** Install it with `sudo pacman -S tree-sitter-cli` (0.26.9), not npm. The nvim-treesitter README requires tree-sitter-cli 0.26.1 or later "via your package manager, **not npm**".
2. **Override directory.** Per-server overrides live in `after/lsp/<server>.lua`, not `lsp/<server>.lua`. Per `:h lsp-config-merge`, `after/lsp` is the layer that is guaranteed to override nvim-lspconfig's `lsp/` files.
3. **Filetype module.** Add `lua/config/filetypes.lua`. Neovim detects compose files as plain `yaml`, and it has no detection for Helm or GitHub-workflow files. The LSP servers and actionlint key on `yaml.docker-compose`, `helm`, `yaml.helm-values` and `yaml.ghaction`.
4. **shellcheck.** shellcheck runs through bashls only; bashls calls shellcheck when it is on PATH. Adding it to nvim-lint as well would duplicate every diagnostic.
5. **No trim-on-save autocmd.** Formatters already trim trailing whitespace. A global trim would also rewrite untouched lines in files that have no formatter.
6. **rust-analyzer from mason.** It is installed via mason because rustup is absent. rustaceanvim's README advises against this (version skew). Once rustup is installed, run `rustup component add rust-analyzer` and drop `rust-analyzer` from the mason list.

## Review Focus

These five failure modes are the most likely to bite in daily use. Each has a test in the task that owns the code.

1. **Missing external tools at startup.** Case: a fresh machine, or a PATH without tree-sitter, dotnet, cargo, terraform or the mason tools. Expected: Neovim starts, opens every fixture file and exits 0 with nothing error-shaped on stderr. Test: `tests/test_startup.lua` (Task 1), which picks up every fixture added later.
2. **Files with no parser or LSP.** Case: a `.txt` file, or an unknown filetype. Expected: no treesitter or LSP errors, and highlighting simply stays off. Tests: `tests/test_startup.lua` (Task 1) and `tests/test_treesitter.lua` (Task 3).
3. **`<Tab>` and `<CR>` with nothing to accept.** Case: Copilot is signed out, no snippet is active and no menu is open. Expected: `<Tab>` indents and `<CR>` inserts a newline. Test: `tests/test_completion.lua` (Task 6).
4. **Saving when the formatter binary is missing.** Case: saving a Rust file while rustfmt is absent. Expected: the write succeeds with no error and the file is left as typed. Test: `tests/test_format.lua` (Task 7).
5. **Helm templates are Go templates, not YAML.** Case: saving a Helm template. Expected: prettier never runs on a `helm` buffer, and the format-on-save toggles really stop formatting. Test: `tests/test_format.lua` (Task 7).

---

## Task 0: Prerequisites (owner action — gate)

The executor cannot run `sudo`. Ask the owner to run the command below, then verify.

- [ ] **Step 1: Ask the owner to install system packages**

Message to the owner:

```
Please run:  ! sudo pacman -S --needed tree-sitter-cli lazygit
Optional, each enables a language that is otherwise skipped in verification:
  ! sudo pacman -S --needed terraform     (terraform_fmt formatting)
  ! sudo pacman -S --needed dotnet-sdk    (C#: roslyn + csharpier)
  ! sudo pacman -S --needed rustup && rustup default stable   (rustfmt, cargo)
```

- [ ] **Step 2: Verify**

Run: `tree-sitter --version; lazygit --version | head -1; for c in terraform dotnet cargo; do command -v $c || echo "$c: absent (optional)"; done`
Expected: tree-sitter 0.26.x and a lazygit version string. Record which optional tools are absent; Task 11 reports them.

---

### Task 1: Test harness, core config, lazy bootstrap, UI

**Files:**
- Create: `tests/helpers.lua`, `tests/run.sh`, `tests/test_core.lua`, `tests/test_startup.lua`
- Create: `tests/fixtures/ft/docker-compose.yml`, `tests/fixtures/ft/.github/workflows/ci.yml`, `tests/fixtures/ft/chart/Chart.yaml`, `tests/fixtures/ft/chart/templates/deployment.yaml`, `tests/fixtures/ft/chart/values.yaml`, `tests/fixtures/ft/plain.yaml`, `tests/fixtures/ft/notes.txt`
- Create: `init.lua`, `lua/config/options.lua`, `lua/config/filetypes.lua`, `lua/config/keymaps.lua`, `lua/config/autocmds.lua`, `lua/config/lazy.lua`, `lua/plugins/ui.lua`, `.stylua.toml`
- Create (generated): `lazy-lock.json`

**Interfaces:**
- Produces `tests/helpers.lua`, which every later test uses as `local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")`:
  - `T.root: string` is the config dir, and `T.fixtures: string` is `T.root .. "/tests/fixtures"`.
  - `T.ok(cond: any, msg: string)` records a pass or a fail.
  - `T.eq(got: any, want: any, msg: string)` compares with a deep equal.
  - `T.wait(ms: integer, pred: fun(): boolean): boolean` wraps `vim.wait` with a 50 ms poll.
  - `T.has_map(mode: string, lhs: string): boolean` checks the current buffer's maps first, then global ones.
  - `T.check_maps(list: { [1]: string|string[], [2]: string }[])` runs `T.ok(T.has_map(...))` for every mode in each entry.
  - `T.plugin_opts(name: string): table` returns a plugin's resolved lazy `opts`.
  - `T.run(name: string, fn: fun())` runs `fn` after VimEnter and VeryLazy, prints a summary, and exits 0 on success or 1 on failure.
- Produces the augroup `"config"`, which holds the core autocmds.
- Produces the filetypes `yaml.docker-compose`, `yaml.ghaction`, `helm` (inside a chart with `Chart.yaml`) and `yaml.helm-values`.
- Produces the which-key groups; later tasks only add keys, never groups.

- [ ] **Step 1: Write the harness**

`tests/helpers.lua`:

```lua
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
    -- lazy fires VeryLazy on a schedule after VimEnter; wait for it so lazy-loaded plugins are in.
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
```

`tests/run.sh` (mark it executable):

```bash
#!/usr/bin/env bash
# Run tests/test_*.lua (or the files given) in a headless nvim that loads this config.
# `nvim -l` would skip init.lua, so tests go through -c luafile.
set -u
cd "$(dirname "$0")/.."
status=0
files=("$@")
[ ${#files[@]} -eq 0 ] && files=(tests/test_*.lua)
for f in "${files[@]}"; do
  echo "== $f"
  if ! timeout 600 nvim --headless -c "luafile $f"; then
    echo "FAILED: $f"
    status=1
  fi
done
exit $status
```

Run: `chmod +x tests/run.sh`

- [ ] **Step 2: Write fixtures**

`tests/fixtures/ft/docker-compose.yml`:

```yaml
services:
  web:
    image: nginx:1.27
    ports:
      - "8080:80"
```

`tests/fixtures/ft/.github/workflows/ci.yml` (it deliberately references an undefined context property, for actionlint in Task 7):

```yaml
name: ci
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: echo "${{ github.not_a_property }}"
```

`tests/fixtures/ft/chart/Chart.yaml`:

```yaml
apiVersion: v2
name: demo
version: 0.1.0
```

`tests/fixtures/ft/chart/templates/deployment.yaml`:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ .Release.Name }}-web
spec:
  replicas: {{ .Values.replicas }}
```

`tests/fixtures/ft/chart/values.yaml`:

```yaml
replicas: 1
```

`tests/fixtures/ft/plain.yaml`:

```yaml
key: value
```

`tests/fixtures/ft/notes.txt`:

```
Plain text with no language server or parser.
```

- [ ] **Step 3: Write the failing tests**

`tests/test_core.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("core", function()
  T.eq(vim.g.mapleader, " ", "leader is <Space>")
  T.eq(vim.g.maplocalleader, "\\", "local leader is \\")
  T.ok(vim.o.number and vim.o.relativenumber, "line numbers on")
  T.eq(vim.o.expandtab, true, "expandtab")
  T.eq(vim.o.shiftwidth, 2, "shiftwidth 2")
  T.eq(vim.o.undofile, true, "undofile")
  T.eq(vim.o.laststatus, 3, "global statusline")

  T.check_maps({
    { { "n", "i", "x" }, "<C-s>" },
    { "n", "<Esc>" },
    { { "n", "x" }, "<M-j>" },
    { { "n", "x" }, "<M-k>" },
    { "x", "<" },
    { "x", ">" },
    { "n", "n" },
    { "n", "N" },
    { "n", "gco" },
    { "n", "gcO" },
    { { "n", "t" }, "<C-h>" },
    { { "n", "t" }, "<C-j>" },
    { { "n", "t" }, "<C-k>" },
    { { "n", "t" }, "<C-l>" },
    { "n", "<C-Up>" },
    { "n", "<C-Down>" },
    { "n", "<C-Left>" },
    { "n", "<C-Right>" },
    { "n", "<leader>w-" },
    { "n", "<leader>w|" },
    { "n", "<leader>wd" },
    { "n", "<S-h>" },
    { "n", "<S-l>" },
    { "n", "<leader>bb" },
    { "t", "<Esc><Esc>" },
    { "n", "<leader>xq" },
    { "n", "<leader>xl" },
    { "n", "<leader>cd" },
    { "n", "]e" },
    { "n", "[e" },
    { "n", "]w" },
    { "n", "[w" },
    { "n", "<leader>l" },
    { "n", "<leader>qq" },
    { "n", "<leader>?" },
  })

  -- 0.12's global gr* LSP defaults are removed so `gr` (references) fires instantly.
  for _, lhs in ipairs({ "grn", "grr", "gri", "grt", "grx", "gra" }) do
    T.eq(vim.fn.maparg(lhs, "n"), "", lhs .. " removed")
  end
  T.eq(vim.fn.maparg("gra", "x"), "", "gra (visual) removed")

  -- quickfix toggle really toggles
  local qf_open = function()
    return vim.fn.getqflist({ winid = 0 }).winid ~= 0
  end
  vim.fn.maparg("<leader>xq", "n", false, true).callback()
  T.ok(qf_open(), "<leader>xq opens quickfix")
  vim.fn.maparg("<leader>xq", "n", false, true).callback()
  T.ok(not qf_open(), "<leader>xq closes quickfix")

  T.eq(vim.g.colors_name, "kanagawa-wave", "kanagawa wave colorscheme")
  T.ok(package.loaded["lualine"] ~= nil, "lualine loaded")
  T.ok(package.loaded["which-key"] ~= nil, "which-key loaded")

  for _, ev in ipairs({ "TextYankPost", "BufReadPost", "VimResized", "FileType", "FocusGained" }) do
    T.ok(#vim.api.nvim_get_autocmds({ group = "config", event = ev }) > 0, "autocmd " .. ev)
  end

  local want = {
    ["ft/docker-compose.yml"] = "yaml.docker-compose",
    ["ft/.github/workflows/ci.yml"] = "yaml.ghaction",
    ["ft/chart/templates/deployment.yaml"] = "helm",
    ["ft/chart/values.yaml"] = "yaml.helm-values",
    ["ft/plain.yaml"] = "yaml",
  }
  for file, ft in pairs(want) do
    T.eq(vim.filetype.match({ filename = T.fixtures .. "/" .. file }), ft, "filetype " .. file)
  end
end)
```

`tests/test_startup.lua` (Review Focus 1 and 2):

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

-- Start a separate nvim, open files, give LSP/treesitter a moment, quit. Anything error-shaped on
-- stderr (Vim "E123:" errors, Lua "Error" tracebacks) fails the test.
local function start(files, env)
  local args = { vim.v.progpath, "--headless" }
  for _, f in ipairs(files) do
    vim.list_extend(args, { "-c", "edit " .. vim.fn.fnameescape(f) })
  end
  vim.list_extend(args, { "-c", "sleep 3", "-c", "qa!" })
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
```

- [ ] **Step 4: Run the tests to verify they fail**

Run: `tests/run.sh tests/test_core.lua`
Expected: FAIL. `leader is <Space>` fails and so does `kanagawa wave colorscheme`; the exit status is non-zero.

- [ ] **Step 5: Write the core config**

`init.lua`:

```lua
-- Leaders must exist before lazy.nvim loads so plugin keymaps pick them up.
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"
-- Keep filetype plugins from mapping ]] / ]m etc. over our textobject moves.
vim.g.no_plugin_maps = true

require("config.options")
require("config.filetypes")
require("config.keymaps")
require("config.autocmds")
require("config.lazy")
```

`lua/config/options.lua`:

```lua
local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.termguicolors = true
opt.mouse = "a"
opt.clipboard = vim.env.SSH_TTY and "" or "unnamedplus"
opt.undofile = true
opt.ignorecase = true
opt.smartcase = true
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.shiftround = true
opt.smartindent = true
opt.wrap = false
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.splitbelow = true
opt.splitright = true
opt.splitkeep = "screen"
opt.updatetime = 200
opt.timeoutlen = 300
opt.confirm = true
opt.laststatus = 3
opt.showmode = false
opt.completeopt = "menu,menuone,noselect"
opt.inccommand = "split"
opt.list = true
opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }
opt.fillchars = { eob = " " }
opt.winborder = "rounded"
opt.conceallevel = 2
opt.virtualedit = "block"
opt.grepprg = "rg --vimgrep"
opt.grepformat = "%f:%l:%c:%m"
opt.spelllang = { "en" }

vim.diagnostic.config({
  severity_sort = true,
  underline = true,
  signs = true,
  virtual_text = { spacing = 2, source = "if_many" },
  float = { source = "if_many" },
})
```

`lua/config/filetypes.lua`:

```lua
-- Filetype refinements that LSP servers and linters key on.
local function in_chart(path)
  return vim.fs.root(path, "Chart.yaml") ~= nil
end

vim.filetype.add({
  filename = {
    ["docker-compose.yml"] = "yaml.docker-compose",
    ["docker-compose.yaml"] = "yaml.docker-compose",
    ["compose.yml"] = "yaml.docker-compose",
    ["compose.yaml"] = "yaml.docker-compose",
  },
  pattern = {
    [".*/%.github/workflows/.*%.ya?ml"] = "yaml.ghaction",
    [".*/templates/.*%.ya?ml"] = function(path)
      return in_chart(path) and "helm" or nil
    end,
    [".*/templates/.*%.tpl"] = function(path)
      return in_chart(path) and "helm" or nil
    end,
    [".*/values.*%.ya?ml"] = function(path)
      return in_chart(path) and "yaml.helm-values" or nil
    end,
  },
})
```

`lua/config/keymaps.lua`:

```lua
-- Keymaps that need no plugin. Plugin keymaps live in their plugin's spec file.
local map = vim.keymap.set

map({ "n", "i", "x", "s" }, "<C-s>", "<cmd>w<cr><esc>", { desc = "Save file" })
map("n", "<Esc>", "<cmd>nohlsearch<cr><esc>", { desc = "Clear search highlight" })

map("n", "<M-j>", "<cmd>execute 'move .+' . v:count1<cr>==", { desc = "Move line down" })
map("n", "<M-k>", "<cmd>execute 'move .-' . (v:count1 + 1)<cr>==", { desc = "Move line up" })
map("x", "<M-j>", ":<C-u>execute \"'<,'>move '>+\" . v:count1<cr>gv=gv", { desc = "Move selection down" })
map("x", "<M-k>", ":<C-u>execute \"'<,'>move '<-\" . (v:count1 + 1)<cr>gv=gv", { desc = "Move selection up" })

map("x", "<", "<gv", { desc = "Indent left" })
map("x", ">", ">gv", { desc = "Indent right" })
map("n", "n", "nzzzv", { desc = "Next match" })
map("n", "N", "Nzzzv", { desc = "Previous match" })

-- gcc / gc{motion} are built in; these add a fresh comment line.
map("n", "gco", "o<esc>Vcx<esc><cmd>normal gcc<cr>fxa<bs>", { desc = "Add comment below" })
map("n", "gcO", "O<esc>Vcx<esc><cmd>normal gcc<cr>fxa<bs>", { desc = "Add comment above" })

for _, dir in ipairs({ "h", "j", "k", "l" }) do
  map("n", "<C-" .. dir .. ">", "<C-w>" .. dir, { desc = "Go to window " .. dir })
  map("t", "<C-" .. dir .. ">", "<cmd>wincmd " .. dir .. "<cr>", { desc = "Go to window " .. dir })
end
map("n", "<C-Up>", "<cmd>resize +2<cr>", { desc = "Increase height" })
map("n", "<C-Down>", "<cmd>resize -2<cr>", { desc = "Decrease height" })
map("n", "<C-Left>", "<cmd>vertical resize -2<cr>", { desc = "Decrease width" })
map("n", "<C-Right>", "<cmd>vertical resize +2<cr>", { desc = "Increase width" })
map("n", "<leader>w-", "<C-w>s", { desc = "Split below" })
map("n", "<leader>w|", "<C-w>v", { desc = "Split right" })
map("n", "<leader>wd", "<C-w>c", { desc = "Close window" })

map("n", "<S-h>", "<cmd>bprevious<cr>", { desc = "Previous buffer" })
map("n", "<S-l>", "<cmd>bnext<cr>", { desc = "Next buffer" })
map("n", "<leader>bb", "<cmd>e #<cr>", { desc = "Last buffer" })

map("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Leave terminal mode" })

map("n", "<leader>xq", function()
  local open = vim.fn.getqflist({ winid = 0 }).winid ~= 0
  vim.cmd(open and "cclose" or "copen")
end, { desc = "Toggle quickfix list" })
map("n", "<leader>xl", function()
  local open = vim.fn.getloclist(0, { winid = 0 }).winid ~= 0
  local ok, err = pcall(vim.cmd, open and "lclose" or "lopen")
  if not ok then
    vim.notify(err, vim.log.levels.WARN)
  end
end, { desc = "Toggle location list" })

local function diag_jump(count, severity)
  return function()
    vim.diagnostic.jump({ count = count, severity = severity })
  end
end
map("n", "<leader>cd", vim.diagnostic.open_float, { desc = "Line diagnostics" })
map("n", "]e", diag_jump(1, vim.diagnostic.severity.ERROR), { desc = "Next error" })
map("n", "[e", diag_jump(-1, vim.diagnostic.severity.ERROR), { desc = "Previous error" })
map("n", "]w", diag_jump(1, vim.diagnostic.severity.WARN), { desc = "Next warning" })
map("n", "[w", diag_jump(-1, vim.diagnostic.severity.WARN), { desc = "Previous warning" })

map("n", "<leader>l", "<cmd>Lazy<cr>", { desc = "Lazy" })
map("n", "<leader>qq", "<cmd>qa<cr>", { desc = "Quit all" })

-- Drop Neovim 0.12's global gr* LSP defaults so `gr` (references, set on LspAttach) fires without waiting.
for _, lhs in ipairs({ "grn", "grr", "gri", "grt", "grx" }) do
  pcall(vim.keymap.del, "n", lhs)
end
pcall(vim.keymap.del, { "n", "x" }, "gra")
```

`lua/config/autocmds.lua`:

```lua
local group = vim.api.nvim_create_augroup("config", { clear = true })
local function au(event, opts)
  opts.group = group
  vim.api.nvim_create_autocmd(event, opts)
end

au("TextYankPost", {
  callback = function()
    vim.hl.on_yank()
  end,
})

-- Reload files changed outside nvim.
au({ "FocusGained", "TermClose", "TermLeave" }, {
  callback = function()
    if vim.o.buftype ~= "nofile" then
      vim.cmd("checktime")
    end
  end,
})

au("VimResized", {
  callback = function()
    local tab = vim.fn.tabpagenr()
    vim.cmd("tabdo wincmd =")
    vim.cmd("tabnext " .. tab)
  end,
})

-- Restore the cursor to where it was when the file was last closed.
au("BufReadPost", {
  callback = function(ev)
    local skip = { gitcommit = true, gitrebase = true }
    if skip[vim.bo[ev.buf].filetype] or vim.b[ev.buf].last_loc_done then
      return
    end
    vim.b[ev.buf].last_loc_done = true
    local mark = vim.api.nvim_buf_get_mark(ev.buf, '"')
    if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(ev.buf) then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- Close throwaway windows with q.
au("FileType", {
  pattern = { "help", "qf", "man", "checkhealth", "notify", "gitsigns-blame" },
  callback = function(ev)
    vim.bo[ev.buf].buflisted = false
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = ev.buf, silent = true, desc = "Close" })
  end,
})
```

`lua/config/lazy.lua`:

```lua
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  local out = vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "--branch=stable",
    "https://github.com/folke/lazy.nvim.git",
    lazypath,
  })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({ { "Failed to clone lazy.nvim:\n", "ErrorMsg" }, { out, "WarningMsg" } }, true, {})
    if #vim.api.nvim_list_uis() > 0 then
      vim.api.nvim_echo({ { "Press any key to exit..." } }, true, {})
      vim.fn.getchar()
    end
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
  spec = { { import = "plugins" } },
  install = { colorscheme = { "kanagawa-wave", "habamax" } },
  checker = { enabled = false },
  change_detection = { notify = false },
  rocks = { enabled = false },
  performance = {
    rtp = {
      disabled_plugins = { "gzip", "netrwPlugin", "tarPlugin", "tohtml", "tutor", "zipPlugin" },
    },
  },
})
```

`lua/plugins/ui.lua`:

```lua
return {
  {
    "rebelot/kanagawa.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      require("kanagawa").setup({ theme = "wave" })
      vim.cmd.colorscheme("kanagawa-wave")
    end,
  },
  {
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    opts = { options = { theme = "auto", globalstatus = true } },
  },
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
      preset = "helix",
      spec = {
        { "<leader>a", group = "ai" },
        { "<leader>b", group = "buffer" },
        { "<leader>c", group = "code" },
        { "<leader>f", group = "find" },
        { "<leader>g", group = "git" },
        { "<leader>h", group = "hunk" },
        { "<leader>q", group = "quit" },
        { "<leader>s", group = "search" },
        { "<leader>u", group = "ui" },
        { "<leader>w", group = "window" },
        { "<leader>x", group = "diagnostics/quickfix" },
        { "[", group = "prev" },
        { "]", group = "next" },
        { "g", group = "goto" },
        { "gs", group = "surround" },
      },
    },
    keys = {
      {
        "<leader>?",
        function()
          require("which-key").show({ global = false })
        end,
        desc = "Buffer keymaps",
      },
    },
  },
}
```

`.stylua.toml` (stylua would otherwise indent this config with tabs when saved):

```toml
column_width = 120
indent_type = "Spaces"
indent_width = 2
```

- [ ] **Step 6: Install plugins**

Run: `nvim --headless "+Lazy! sync" +qa; echo "exit=$?"`
Expected: `exit=0`, and `lazy-lock.json` exists at the repo root.

- [ ] **Step 7: Run the tests to verify they pass**

Run: `tests/run.sh tests/test_core.lua tests/test_startup.lua`
Expected: both print `N passed, 0 failed`, and the script exits 0.

- [ ] **Step 8: Commit**

```bash
git add init.lua lua/ tests/ .stylua.toml lazy-lock.json
git commit -m "feat: core options, keymaps, autocmds, lazy bootstrap and UI with headless tests"
```

---

### Task 2: snacks.nvim (picker, explorer, notifier, terminal, lazygit, toggles)

**Files:**
- Create: `lua/plugins/snacks.lua`
- Test: `tests/test_snacks.lua`

**Interfaces:**
- Consumes: `T.*` from Task 1.
- Produces the global `Snacks`, available from startup (`lazy = false`, `priority = 1000`). Later tasks call `Snacks.picker.*`, `Snacks.rename.rename_file()` and `Snacks.toggle.new({ name, get, set }):map(lhs)`. They register toggles inside a `User VeryLazy` autocmd, the same pattern this task uses.

- [ ] **Step 1: Write the failing test**

`tests/test_snacks.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("snacks", function()
  T.ok(type(Snacks) == "table", "Snacks global exists")

  T.check_maps({
    { "n", "<leader><space>" },
    { "n", "<leader>/" },
    { "n", "<leader>e" },
    { "n", "<leader>n" },
    { "n", "<leader>un" },
    { "n", "<leader>ff" },
    { "n", "<leader>fg" },
    { "n", "<leader>fr" },
    { "n", "<leader>fb" },
    { "n", "<leader>fc" },
    { "n", "<leader>fp" },
    { "n", "<leader>sg" },
    { { "n", "x" }, "<leader>sw" },
    { "n", "<leader>sb" },
    { "n", "<leader>ss" },
    { "n", "<leader>sS" },
    { "n", "<leader>sd" },
    { "n", "<leader>sD" },
    { "n", "<leader>sh" },
    { "n", "<leader>sk" },
    { "n", "<leader>sc" },
    { "n", "<leader>sm" },
    { "n", "<leader>su" },
    { "n", "<leader>sr" },
    { "n", "<leader>gg" },
    { "n", "<leader>gs" },
    { "n", "<leader>gl" },
    { "n", "<leader>gb" },
    { { "n", "x" }, "<leader>gB" },
    { "n", "<leader>bd" },
    { "n", "<leader>bo" },
    { { "n", "t" }, "<C-/>" },
    { { "n", "t" }, "<C-_>" },
    { { "n", "t" }, "]]" },
    { { "n", "t" }, "[[" },
    { "n", "<leader>ud" },
    { "n", "<leader>uh" },
    { "n", "<leader>uw" },
    { "n", "<leader>us" },
    { "n", "<leader>ul" },
    { "n", "<leader>uL" },
    { "n", "<leader>uc" },
    { "n", "<leader>uT" },
    { "n", "<leader>ub" },
    { "n", "<leader>uz" },
    { "n", "<leader>wm" },
  })

  -- toggles flip the real option
  local before = vim.wo.wrap
  vim.fn.maparg("<leader>uw", "n", false, true).callback()
  T.eq(vim.wo.wrap, not before, "<leader>uw toggles wrap")
  vim.fn.maparg("<leader>uc", "n", false, true).callback()
  T.eq(vim.wo.conceallevel, 0, "<leader>uc turns conceal off")

  -- the files picker really lists files
  local picker = Snacks.picker.files({ cwd = T.root })
  T.ok(T.wait(10000, function()
    return #picker:items() > 0
  end), "files picker finds files")
  picker:close()

  -- the explorer opens its list buffer (claudecode's <leader>as keys on this filetype in Task 10)
  Snacks.explorer()
  T.ok(T.wait(10000, function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "snacks_picker_list" then
        return true
      end
    end
    return false
  end), "explorer opens snacks_picker_list")
  for _, p in ipairs(Snacks.picker.get({ source = "explorer" })) do
    p:close()
  end
end)
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `tests/run.sh tests/test_snacks.lua`
Expected: FAIL on `Snacks global exists`, and every map check fails.

- [ ] **Step 3: Write `lua/plugins/snacks.lua`**

```lua
return {
  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    opts = {
      bigfile = { enabled = true },
      dashboard = { enabled = true },
      explorer = { enabled = true },
      indent = { enabled = true },
      input = { enabled = true },
      notifier = { enabled = true, timeout = 3000 },
      picker = { enabled = true },
      quickfile = { enabled = true },
      words = { enabled = true },
    },
    -- stylua: ignore
    keys = {
      { "<leader><space>", function() Snacks.picker.smart() end, desc = "Find files (smart)" },
      { "<leader>/", function() Snacks.picker.grep() end, desc = "Grep" },
      { "<leader>e", function() Snacks.explorer() end, desc = "Explorer" },
      { "<leader>n", function() Snacks.picker.notifications() end, desc = "Notification history" },
      { "<leader>un", function() Snacks.notifier.hide() end, desc = "Dismiss notifications" },
      -- find
      { "<leader>ff", function() Snacks.picker.files() end, desc = "Find files" },
      { "<leader>fg", function() Snacks.picker.git_files() end, desc = "Find git files" },
      { "<leader>fr", function() Snacks.picker.recent() end, desc = "Recent files" },
      { "<leader>fb", function() Snacks.picker.buffers() end, desc = "Buffers" },
      { "<leader>fc", function() Snacks.picker.files({ cwd = vim.fn.stdpath("config") }) end, desc = "Config files" },
      { "<leader>fp", function() Snacks.picker.projects() end, desc = "Projects" },
      -- search
      { "<leader>sg", function() Snacks.picker.grep() end, desc = "Grep" },
      { "<leader>sw", function() Snacks.picker.grep_word() end, mode = { "n", "x" }, desc = "Grep word/selection" },
      { "<leader>sb", function() Snacks.picker.lines() end, desc = "Buffer lines" },
      { "<leader>ss", function() Snacks.picker.lsp_symbols() end, desc = "LSP symbols" },
      { "<leader>sS", function() Snacks.picker.lsp_workspace_symbols() end, desc = "LSP workspace symbols" },
      { "<leader>sd", function() Snacks.picker.diagnostics() end, desc = "Diagnostics" },
      { "<leader>sD", function() Snacks.picker.diagnostics_buffer() end, desc = "Buffer diagnostics" },
      { "<leader>sh", function() Snacks.picker.help() end, desc = "Help pages" },
      { "<leader>sk", function() Snacks.picker.keymaps() end, desc = "Keymaps" },
      { "<leader>sc", function() Snacks.picker.command_history() end, desc = "Command history" },
      { "<leader>sm", function() Snacks.picker.marks() end, desc = "Marks" },
      { "<leader>su", function() Snacks.picker.undo() end, desc = "Undo history" },
      { "<leader>sr", function() Snacks.picker.resume() end, desc = "Resume picker" },
      -- git
      { "<leader>gg", function() Snacks.lazygit() end, desc = "Lazygit" },
      { "<leader>gs", function() Snacks.picker.git_status() end, desc = "Git status" },
      { "<leader>gl", function() Snacks.picker.git_log() end, desc = "Git log" },
      { "<leader>gb", function() Snacks.picker.git_branches() end, desc = "Git branches" },
      { "<leader>gB", function() Snacks.gitbrowse() end, mode = { "n", "x" }, desc = "Open on GitHub" },
      -- buffers
      { "<leader>bd", function() Snacks.bufdelete() end, desc = "Delete buffer" },
      { "<leader>bo", function() Snacks.bufdelete.other() end, desc = "Delete other buffers" },
      -- terminal (many terminals send <C-/> as <C-_>)
      { "<C-/>", function() Snacks.terminal() end, mode = { "n", "t" }, desc = "Toggle terminal" },
      { "<C-_>", function() Snacks.terminal() end, mode = { "n", "t" }, desc = "which_key_ignore" },
      -- references to the word under the cursor
      { "]]", function() Snacks.words.jump(vim.v.count1) end, mode = { "n", "t" }, desc = "Next reference" },
      { "[[", function() Snacks.words.jump(-vim.v.count1) end, mode = { "n", "t" }, desc = "Previous reference" },
    },
    init = function()
      vim.api.nvim_create_autocmd("User", {
        pattern = "VeryLazy",
        once = true,
        callback = function()
          Snacks.toggle.diagnostics():map("<leader>ud")
          Snacks.toggle.inlay_hints():map("<leader>uh")
          Snacks.toggle.option("wrap", { name = "Wrap" }):map("<leader>uw")
          Snacks.toggle.option("spell", { name = "Spelling" }):map("<leader>us")
          Snacks.toggle.line_number():map("<leader>ul")
          Snacks.toggle.option("relativenumber", { name = "Relative number" }):map("<leader>uL")
          Snacks.toggle.option("conceallevel", { off = 0, on = 2, name = "Conceal" }):map("<leader>uc")
          Snacks.toggle.treesitter():map("<leader>uT")
          Snacks.toggle.option("background", { off = "light", on = "dark", name = "Dark background" }):map("<leader>ub")
          Snacks.toggle.zen():map("<leader>uz")
          Snacks.toggle.zoom():map("<leader>wm")
        end,
      })
    end,
  },
}
```

- [ ] **Step 4: Install and run the tests**

Run: `nvim --headless "+Lazy! sync" +qa && tests/run.sh tests/test_snacks.lua tests/test_core.lua tests/test_startup.lua`
Expected: all three pass with `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add lua/plugins/snacks.lua tests/test_snacks.lua lazy-lock.json
git commit -m "feat: snacks picker, explorer, notifier, terminal, lazygit and UI toggles"
```

---

### Task 3: Treesitter (parsers, highlight, indent, structural moves) + language fixtures

**Files:**
- Create: `lua/plugins/treesitter.lua`
- Create fixtures: `tests/fixtures/lang/sample.ts`, `sample.py`, `go/go.mod`, `go/main.go`, `sample.lua`, `sample.c`, `sample.sh`, `sample.yaml`, `sample.json`, `Dockerfile`, `main.tf`, `sample.toml`, `rust/Cargo.toml`, `rust/src/main.rs`, `sample.cs`
- Test: `tests/test_treesitter.lua`

**Interfaces:**
- Consumes: `T.*`.
- Produces: `require("plugins.treesitter")[1].opts.parsers: string[]`, the single parser list, used by the config and by the test. Also produces the `textobjects` queries on the runtimepath, which mini.ai (Task 4) reads. Language fixtures in `tests/fixtures/lang/` are reused by Tasks 5, 7, 9 and 10. `sample.lua` must keep its two top-level functions at lines 1 and 5.

- [ ] **Step 1: Write the fixtures**

`tests/fixtures/lang/sample.ts`:

```ts
export function greet(name: string): string {
  return `hello ${name}`;
}
```

`tests/fixtures/lang/sample.py`:

```python
def greet(name: str) -> str:
    return f"hello {name}"
```

`tests/fixtures/lang/go/go.mod`:

```
module example.com/sample

go 1.23
```

`tests/fixtures/lang/go/main.go`:

```go
package main

import "fmt"

func main() {
	fmt.Println("hello")
}
```

`tests/fixtures/lang/sample.lua` (the line numbers matter to the move test):

```lua
local function first()
  return 1
end

local function second(a, b)
  return a + b
end

return { first = first, second = second }
```

`tests/fixtures/lang/sample.c`:

```c
#include <stdio.h>

int main(void) {
  printf("hello\n");
  return 0;
}
```

`tests/fixtures/lang/sample.sh` (the unquoted `$1` is deliberate: shellcheck SC2086, used in Task 7):

```bash
#!/usr/bin/env bash
echo $1
```

`tests/fixtures/lang/sample.yaml`:

```yaml
name: sample
items:
  - one
  - two
```

`tests/fixtures/lang/sample.json`:

```json
{
  "name": "sample",
  "version": "1.0.0"
}
```

`tests/fixtures/lang/Dockerfile` (the untagged image is deliberate: hadolint DL3006, used in Task 7):

```dockerfile
FROM ubuntu
RUN echo hello
```

`tests/fixtures/lang/main.tf`:

```hcl
resource "null_resource" "example" {
  triggers = {
    always = "yes"
  }
}
```

`tests/fixtures/lang/sample.toml`:

```toml
[package]
name = "sample"
```

`tests/fixtures/lang/rust/Cargo.toml`:

```toml
[package]
name = "sample"
version = "0.1.0"
edition = "2021"
```

`tests/fixtures/lang/rust/src/main.rs`:

```rust
fn main() {
    println!("hello");
}
```

`tests/fixtures/lang/sample.cs`:

```csharp
public class Sample
{
    public static void Main() { System.Console.WriteLine("hello"); }
}
```

- [ ] **Step 2: Write the failing test**

`tests/test_treesitter.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("treesitter", function()
  local ok, spec = pcall(require, "plugins.treesitter")
  T.ok(ok, "plugins.treesitter loads")
  local want = ok and spec[1].opts.parsers or {}
  local installed = require("nvim-treesitter").get_installed("parsers")
  for _, p in ipairs(want) do
    T.ok(vim.tbl_contains(installed, p), "parser installed: " .. p)
  end

  local files = {
    "lang/sample.ts",
    "lang/sample.py",
    "lang/go/main.go",
    "lang/sample.lua",
    "lang/sample.c",
    "lang/sample.sh",
    "lang/sample.yaml",
    "lang/sample.json",
    "lang/Dockerfile",
    "lang/main.tf",
    "lang/sample.toml",
    "lang/rust/src/main.rs",
    "lang/sample.cs",
    "ft/docker-compose.yml",
    "ft/.github/workflows/ci.yml",
    "ft/chart/templates/deployment.yaml",
  }
  for _, f in ipairs(files) do
    vim.cmd.edit(T.fixtures .. "/" .. f)
    local buf = vim.api.nvim_get_current_buf()
    T.ok(vim.treesitter.highlighter.active[buf] ~= nil, "highlight active: " .. f)
  end

  vim.cmd.edit(T.fixtures .. "/lang/sample.lua")
  T.ok(vim.bo.indentexpr:find("nvim%-treesitter") ~= nil, "treesitter indentexpr on lua")

  T.check_maps({
    { { "n", "x", "o" }, "]f" },
    { { "n", "x", "o" }, "[f" },
    { { "n", "x", "o" }, "]c" },
    { { "n", "x", "o" }, "[c" },
    { { "n", "x", "o" }, "]a" },
    { { "n", "x", "o" }, "[a" },
  })
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal ]f")
  T.eq(vim.fn.line("."), 5, "]f jumps to the next function")
  vim.cmd("normal [f")
  T.eq(vim.fn.line("."), 1, "[f jumps back")

  -- Review Focus 2: buffers with no parser stay quiet
  vim.cmd.edit(T.fixtures .. "/ft/notes.txt")
  T.ok(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] == nil, "no highlighter on .txt")
  vim.cmd.enew()
  T.ok(pcall(function()
    vim.bo.filetype = "definitely_not_a_language"
  end), "unknown filetype raises no error")
end)
```

- [ ] **Step 3: Run the test to verify it fails**

Run: `tests/run.sh tests/test_treesitter.lua`
Expected: FAIL on `plugins.treesitter loads`, and then with an error because `nvim-treesitter` is not installed.

- [ ] **Step 4: Write `lua/plugins/treesitter.lua`**

```lua
return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false, -- does not support lazy-loading
    build = ":TSUpdate",
    opts = {
      parsers = {
        "bash", "c", "c_sharp", "diff", "dockerfile", "git_rebase", "gitcommit", "gitignore",
        "go", "gomod", "gosum", "hcl", "helm", "javascript", "jsdoc", "json", "json5", "lua",
        "luadoc", "markdown", "markdown_inline", "printf", "python", "query", "regex", "rust",
        "terraform", "toml", "tsx", "typescript", "vim", "vimdoc", "yaml",
      },
    },
    config = function(_, opts)
      if vim.fn.executable("tree-sitter") == 1 then
        require("nvim-treesitter").install(opts.parsers) -- async; a no-op once installed
      else
        vim.notify("tree-sitter CLI not found; parsers not installed (sudo pacman -S tree-sitter-cli)", vim.log.levels.WARN)
      end

      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("treesitter_start", { clear = true }),
        callback = function(ev)
          -- get_lang also resolves compound filetypes such as yaml.docker-compose -> yaml
          local lang = vim.treesitter.language.get_lang(ev.match)
          if not lang then
            return
          end
          local ok, added = pcall(vim.treesitter.language.add, lang)
          if not (ok and added) then
            return
          end
          vim.treesitter.start(ev.buf, lang)
          if vim.treesitter.query.get(lang, "indents") then
            vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main",
    event = "VeryLazy",
    opts = { move = { set_jumps = true } },
    config = function(_, opts)
      require("nvim-treesitter-textobjects").setup(opts)
      local move = require("nvim-treesitter-textobjects.move")
      local function map(lhs, fn, query, desc, keep_diff)
        vim.keymap.set({ "n", "x", "o" }, lhs, function()
          if keep_diff and vim.wo.diff then
            return vim.cmd.normal({ lhs, bang = true })
          end
          move[fn](query, "textobjects")
        end, { desc = desc })
      end
      map("]f", "goto_next_start", "@function.outer", "Next function")
      map("[f", "goto_previous_start", "@function.outer", "Previous function")
      map("]c", "goto_next_start", "@class.outer", "Next class", true)
      map("[c", "goto_previous_start", "@class.outer", "Previous class", true)
      map("]a", "goto_next_start", "@parameter.inner", "Next argument")
      map("[a", "goto_previous_start", "@parameter.inner", "Previous argument")
    end,
  },
}
```

- [ ] **Step 5: Install plugins and parsers synchronously**

Run: `nvim --headless "+Lazy! sync" +qa && nvim --headless -c "lua require('nvim-treesitter').install(require('plugins.treesitter')[1].opts.parsers, { summary = true }):wait(900000)" -c qa`
Expected: exit 0. Afterwards, `ls ~/.local/share/nvim/site/parser | wc -l` shows at least 33.

- [ ] **Step 6: Run the tests to verify they pass**

Run: `tests/run.sh tests/test_treesitter.lua tests/test_startup.lua`
Expected: both report `0 failed`. The startup test now also opens the new language fixtures with an empty PATH.

- [ ] **Step 7: Commit**

```bash
git add lua/plugins/treesitter.lua tests/test_treesitter.lua tests/fixtures/lang lazy-lock.json
git commit -m "feat: treesitter main branch with parsers, highlight, indent and structural moves"
```

---

### Task 4: Editing (mini.ai, mini.surround, mini.pairs, flash)

**Files:**
- Create: `lua/plugins/editor.lua`
- Test: `tests/test_editor.lua`

**Interfaces:**
- Consumes: the textobjects queries and the Lua parser from Task 3.
- Produces text objects `f c o a u t q b` (plus the `n`/`l` next/last suffixes), surround under `gs*`, auto-pairs, and flash on `s S r R` plus `<C-s>` in the command line.

- [ ] **Step 1: Write the failing test**

`tests/test_editor.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local function buffer(lines, ft, cursor)
  vim.cmd.enew({ bang = true })
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  if ft then
    vim.bo.filetype = ft
  end
  vim.api.nvim_win_set_cursor(0, cursor or { 1, 0 })
end

local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

T.run("editor", function()
  -- mini.surround on the gs prefix
  buffer({ "hello world" })
  vim.cmd('normal gsaiw"')
  T.eq(lines(), { '"hello" world' }, 'gsaiw" wraps word')
  vim.api.nvim_win_set_cursor(0, { 1, 2 })
  vim.cmd("normal gsr\"'")
  T.eq(lines(), { "'hello' world" }, "gsr replaces surrounding")
  vim.cmd("normal gsd'")
  T.eq(lines(), { "hello world" }, "gsd deletes surrounding")

  -- mini.ai argument, quote, function-call objects
  buffer({ "foo(bar, baz)" }, nil, { 1, 4 })
  vim.cmd("normal daa")
  T.eq(lines(), { "foo(baz)" }, "daa deletes an argument")
  buffer({ [[x = call("in quotes")]] }, nil, { 1, 0 })
  vim.cmd("normal ciqnew")
  T.eq(lines(), { [[x = call("new")]] }, "ciq changes the next quote")
  buffer({ "x = call(1) + 2" }, nil, { 1, 5 })
  vim.cmd("normal dau")
  T.eq(lines(), { "x =  + 2" }, "dau deletes a function call")

  -- treesitter-backed function object
  buffer({ "local function a()", "  return 1", "end", "", "local b = 2" }, "lua", { 2, 2 })
  vim.cmd("normal daf")
  T.ok(not table.concat(lines(), "\n"):find("function a"), "daf deletes the lua function")

  -- mini.pairs
  buffer({ "" })
  vim.api.nvim_feedkeys(vim.keycode("i(x<Esc>"), "tx", false)
  T.eq(lines(), { "(x)" }, "( auto-closes")

  T.check_maps({
    { { "n", "x", "o" }, "s" },
    { { "n", "x", "o" }, "S" },
    { "o", "r" },
    { { "o", "x" }, "R" },
    { "c", "<C-s>" },
  })
end)
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `tests/run.sh tests/test_editor.lua`
Expected: FAIL on `gsaiw" wraps word` and the other editing checks.

- [ ] **Step 3: Write `lua/plugins/editor.lua`**

```lua
return {
  {
    "nvim-mini/mini.nvim",
    version = false,
    event = "VeryLazy",
    config = function()
      local ai = require("mini.ai")
      local ts = ai.gen_spec.treesitter
      ai.setup({
        n_lines = 500,
        custom_textobjects = {
          f = ts({ a = "@function.outer", i = "@function.inner" }),
          c = ts({ a = "@class.outer", i = "@class.inner" }),
          o = ts({
            a = { "@block.outer", "@conditional.outer", "@loop.outer" },
            i = { "@block.inner", "@conditional.inner", "@loop.inner" },
          }),
          u = ai.gen_spec.function_call(),
        },
      })
      -- gs prefix because flash owns s
      require("mini.surround").setup({
        mappings = {
          add = "gsa",
          delete = "gsd",
          find = "gsf",
          find_left = "gsF",
          highlight = "gsh",
          replace = "gsr",
        },
      })
      require("mini.pairs").setup()
    end,
  },
  {
    "folke/flash.nvim",
    event = "VeryLazy",
    opts = {},
    -- stylua: ignore
    keys = {
      { "s", mode = { "n", "x", "o" }, function() require("flash").jump() end, desc = "Flash" },
      { "S", mode = { "n", "x", "o" }, function() require("flash").treesitter() end, desc = "Flash treesitter" },
      { "r", mode = "o", function() require("flash").remote() end, desc = "Remote flash" },
      { "R", mode = { "o", "x" }, function() require("flash").treesitter_search() end, desc = "Treesitter search" },
      { "<C-s>", mode = { "c" }, function() require("flash").toggle() end, desc = "Toggle flash search" },
    },
  },
}
```

Note: mini.ai's `an`/`in` (next object) override Neovim 0.12's built-in visual `an`/`in` incremental selection. This is intended: the keymap reference assigns `n`/`l` to next/last.

- [ ] **Step 4: Install and run tests**

Run: `nvim --headless "+Lazy! sync" +qa && tests/run.sh tests/test_editor.lua tests/test_startup.lua`
Expected: both report `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add lua/plugins/editor.lua tests/test_editor.lua lazy-lock.json
git commit -m "feat: mini.ai/surround/pairs text editing and flash jumps"
```

---

### Task 5: LSP (mason, servers, per-server overrides, LspAttach keymaps)

**Files:**
- Create: `lua/plugins/lsp.lua`, `after/lsp/lua_ls.lua`, `after/lsp/jsonls.lua`, `after/lsp/yamlls.lua`
- Test: `tests/test_lsp.lua`

**Interfaces:**
- Consumes: `Snacks.picker.lsp_*` and `Snacks.rename.rename_file()` (Task 2); the fixtures (Tasks 1 and 3).
- Produces:
  - Mason's bin dir on PATH from startup (`lazy = false`).
  - Binaries installed for every server and tool below, including `copilot-language-server` (used by Task 10) and `rust-analyzer` (used by Task 9).
  - The augroup `"lsp_attach"`, which sets buffer maps for every client except `copilot`.
  - The `:MasonToolsInstallSync` command.

- [ ] **Step 1: Write the failing test**

`tests/test_lsp.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local function attached(buf, name)
  return T.wait(45000, function()
    return #vim.lsp.get_clients({ bufnr = buf, name = name }) > 0
  end)
end

T.run("lsp", function()
  T.check_maps({ { "n", "<leader>M" } })
  T.ok(vim.env.PATH:find(vim.fn.stdpath("data") .. "/mason/bin", 1, true) ~= nil, "mason bin on PATH")
  for _, bin in ipairs({
    "prettierd", "goimports", "gofumpt", "stylua", "clang-format", "shfmt", "shellcheck",
    "hadolint", "actionlint", "rust-analyzer", "copilot-language-server",
  }) do
    T.ok(vim.fn.executable(bin) == 1, "installed: " .. bin)
  end

  local cases = {
    { "lang/sample.ts", { "vtsls" } },
    { "lang/sample.py", { "basedpyright", "ruff" } },
    { "lang/go/main.go", { "gopls" } },
    { "lang/sample.lua", { "lua_ls" } },
    { "lang/sample.c", { "clangd" } },
    { "lang/sample.sh", { "bashls" } },
    { "lang/sample.yaml", { "yamlls" } },
    { "lang/sample.json", { "jsonls" } },
    { "lang/Dockerfile", { "dockerls" } },
    { "lang/main.tf", { "terraformls" } },
    { "lang/sample.toml", { "taplo" } },
    { "ft/docker-compose.yml", { "docker_compose_language_service", "yamlls" } },
    { "ft/.github/workflows/ci.yml", { "yamlls" } },
    { "ft/chart/templates/deployment.yaml", { "helm_ls" } },
  }
  for _, c in ipairs(cases) do
    vim.cmd.edit(T.fixtures .. "/" .. c[1])
    local buf = vim.api.nvim_get_current_buf()
    for _, name in ipairs(c[2]) do
      T.ok(attached(buf, name), c[1] .. " -> " .. name)
    end
  end

  -- servers owned by other plugins are never enabled here
  T.ok(not vim.lsp.is_enabled("rust_analyzer"), "rust_analyzer not enabled (rustaceanvim owns it)")
  T.ok(not vim.lsp.is_enabled("roslyn_ls"), "roslyn_ls not enabled (roslyn.nvim owns it)")

  -- JSON schemas from SchemaStore reach jsonls
  vim.cmd.edit(T.fixtures .. "/lang/sample.json")
  local jsonls = vim.lsp.get_clients({ bufnr = 0, name = "jsonls" })[1]
  T.ok(jsonls and #vim.tbl_get(jsonls.config, "settings", "json", "schemas") > 100, "jsonls has SchemaStore schemas")

  -- LspAttach keymaps on a real LSP buffer
  vim.cmd.edit(T.fixtures .. "/lang/sample.lua")
  attached(0, "lua_ls")
  T.check_maps({
    { "n", "gd" },
    { "n", "gD" },
    { "n", "gr" },
    { "n", "gI" },
    { "n", "gy" },
    { "n", "gK" },
    { { "n", "x" }, "<leader>ca" },
    { "n", "<leader>cr" },
    { "n", "<leader>cR" },
    { "n", "<leader>co" },
    { "n", "<leader>cl" },
  })
  T.eq(vim.fn.maparg("gr", "n", false, true).nowait, 1, "gr is nowait")
  T.eq(vim.fn.maparg("gr", "n", false, true).buffer, 1, "gr is buffer-local")

  vim.cmd.edit(T.fixtures .. "/lang/sample.c")
  attached(0, "clangd")
  T.check_maps({ { "n", "<leader>ch" } })
end)
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `tests/run.sh tests/test_lsp.lua`
Expected: FAIL on `map n <leader>M`, `mason bin on PATH`, and every `->` attach check (each waits 45 s).

- [ ] **Step 3: Write `lua/plugins/lsp.lua`**

```lua
-- Servers enabled through native vim.lsp.enable (defaults come from nvim-lspconfig's lsp/*.lua,
-- overrides from after/lsp/*.lua). rust-analyzer and roslyn are started by their own plugins.
local servers = {
  "vtsls", "eslint", "basedpyright", "ruff", "gopls", "lua_ls", "clangd", "bashls", "yamlls",
  "jsonls", "dockerls", "docker_compose_language_service", "terraformls", "helm_ls", "taplo",
  "copilot",
}

-- Formatters, linters and plugin-managed servers (mason package names).
local tools = {
  "prettierd", "goimports", "gofumpt", "stylua", "clang-format", "shfmt", "shellcheck",
  "hadolint", "actionlint", "rust-analyzer",
}
if vim.fn.executable("dotnet") == 1 then
  vim.list_extend(tools, { "roslyn", "csharpier" })
end

local function on_attach(ev)
  local client = vim.lsp.get_client_by_id(ev.data.client_id)
  if not client or client.name == "copilot" then
    return -- copilot only provides ghost text (ai.lua)
  end
  local function map(mode, lhs, rhs, desc, extra)
    vim.keymap.set(mode, lhs, rhs, vim.tbl_extend("force", { buffer = ev.buf, desc = desc }, extra or {}))
  end
  -- stylua: ignore start
  map("n", "gd", function() Snacks.picker.lsp_definitions() end, "Go to definition")
  map("n", "gD", function() Snacks.picker.lsp_declarations() end, "Go to declaration")
  map("n", "gr", function() Snacks.picker.lsp_references() end, "References", { nowait = true })
  map("n", "gI", function() Snacks.picker.lsp_implementations() end, "Go to implementation")
  map("n", "gy", function() Snacks.picker.lsp_type_definitions() end, "Go to type definition")
  map("n", "gK", vim.lsp.buf.signature_help, "Signature help")
  map({ "n", "x" }, "<leader>ca", vim.lsp.buf.code_action, "Code action")
  map("n", "<leader>cr", vim.lsp.buf.rename, "Rename symbol")
  map("n", "<leader>cR", function() Snacks.rename.rename_file() end, "Rename file")
  map("n", "<leader>co", function()
    vim.lsp.buf.code_action({ apply = true, context = { only = { "source.organizeImports" }, diagnostics = {} } })
  end, "Organise imports")
  map("n", "<leader>cl", "<cmd>checkhealth vim.lsp<cr>", "LSP status")
  -- stylua: ignore end
  if client.name == "clangd" then
    map("n", "<leader>ch", "<cmd>LspClangdSwitchSourceHeader<cr>", "Switch source/header")
  end
end

return {
  {
    "mason-org/mason.nvim",
    lazy = false, -- puts mason/bin on PATH before any server starts
    keys = { { "<leader>M", "<cmd>Mason<cr>", desc = "Mason" } },
    opts = {
      registries = {
        "github:mason-org/mason-registry",
        "github:Crashdummyy/mason-registry", -- provides the "roslyn" package
      },
    },
  },
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    lazy = false,
    dependencies = {
      "mason-org/mason.nvim",
      -- only used to translate lspconfig names to mason package names; we enable servers ourselves
      { "mason-org/mason-lspconfig.nvim", dependencies = { "neovim/nvim-lspconfig" }, opts = { automatic_enable = false } },
    },
    opts = {
      ensure_installed = vim.list_extend(vim.deepcopy(servers), tools),
      run_on_start = true,
    },
  },
  {
    "neovim/nvim-lspconfig",
    lazy = false,
    dependencies = { "mason-org/mason.nvim", "b0o/SchemaStore.nvim" },
    config = function()
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("lsp_attach", { clear = true }),
        callback = on_attach,
      })
      vim.lsp.enable(servers)
    end,
  },
  { "b0o/SchemaStore.nvim", lazy = true },
  {
    "folke/lazydev.nvim",
    ft = "lua",
    opts = { library = { { path = "${3rd}/luv/library", words = { "vim%.uv" } } } },
  },
}
```

- [ ] **Step 4: Write the overrides**

`after/lsp/lua_ls.lua`:

```lua
return {
  settings = {
    Lua = {
      workspace = { checkThirdParty = false },
      hint = { enable = true },
      completion = { callSnippet = "Replace" },
    },
  },
}
```

`after/lsp/jsonls.lua`:

```lua
-- SchemaStore is a lazy plugin; lazy.nvim loads it on this require.
return {
  settings = {
    json = {
      schemas = require("schemastore").json.schemas(),
      validate = { enable = true },
    },
  },
}
```

`after/lsp/yamlls.lua`:

```lua
return {
  -- nvim-lspconfig's list plus our GitHub-workflow filetype (lua/config/filetypes.lua)
  filetypes = { "yaml", "yaml.docker-compose", "yaml.gitlab", "yaml.helm-values", "yaml.ghaction" },
  settings = {
    yaml = {
      -- SchemaStore.nvim replaces yamlls' built-in store
      schemaStore = { enable = false, url = "" },
      schemas = require("schemastore").yaml.schemas(),
    },
  },
}
```

- [ ] **Step 5: Install plugins, then tools (this is slow; run it in the background)**

Run: `nvim --headless "+Lazy! sync" +qa && nvim --headless -c "MasonToolsInstallSync" -c qa`. Use a 20-minute timeout and `run_in_background`.
Then run: `ls ~/.local/share/nvim/mason/bin`
Expected: entries for every server and tool in `servers` and `tools`. If mason-tool-installer reports an unknown package name, get the correct name from `:Mason`'s search and fix it in `tools`. The names in this plan could not be checked against the registry in advance.

- [ ] **Step 6: Run the tests to verify they pass**

Run: `tests/run.sh tests/test_lsp.lua tests/test_core.lua tests/test_startup.lua`
Expected: all report `0 failed`. If a single attach check fails, open that fixture interactively and run `:checkhealth vim.lsp` to see why before changing anything.

- [ ] **Step 7: Commit**

```bash
git add lua/plugins/lsp.lua after/lsp tests/test_lsp.lua lazy-lock.json
git commit -m "feat: native LSP with mason-installed servers, SchemaStore and LspAttach keymaps"
```

---

### Task 6: Completion (blink.cmp) with Copilot-aware `<Tab>`

**Files:**
- Create: `lua/plugins/completion.lua`
- Test: `tests/test_completion.lua`

**Interfaces:**
- Consumes: `vim.lsp.inline_completion.get(): boolean`, a Neovim 0.12 built-in; Task 10 turns it on for copilot.
- Produces: blink loaded at startup (so its capabilities reach every server through `vim.lsp.config("*")`); `<CR>` accepts; the `<Tab>` chain is Copilot, then snippet-forward, then a literal Tab; `<C-k>` gives signature help in insert mode.

- [ ] **Step 1: Write the failing test**

`tests/test_completion.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local function type_in_new_buffer(keys)
  vim.cmd.enew({ bang = true })
  vim.api.nvim_feedkeys(vim.keycode(keys), "tx", false)
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

T.run("completion", function()
  T.ok(package.loaded["blink.cmp"] ~= nil, "blink.cmp loaded at startup")
  local caps = vim.lsp.config["*"] and vim.lsp.config["*"].capabilities
  T.eq(vim.tbl_get(caps or {}, "textDocument", "completion", "completionItem", "snippetSupport"), true,
    "blink capabilities applied to every server")

  local opts = T.plugin_opts("blink.cmp")
  T.eq(opts.keymap.preset, "enter", "enter preset: <CR> accepts, <C-k> signature")
  T.eq(type(opts.keymap["<Tab>"][1]), "function", "<Tab> tries Copilot first")
  T.eq({ opts.keymap["<Tab>"][2], opts.keymap["<Tab>"][3] }, { "snippet_forward", "fallback" }, "<Tab> fallbacks")
  T.ok(not vim.tbl_contains(opts.sources.default, "copilot"), "copilot is not a completion source")
  T.ok(vim.tbl_contains(opts.sources.default, "lazydev"), "lazydev source present")

  -- Review Focus 3: with nothing to accept, keys keep their plain meaning
  T.eq(type_in_new_buffer("i<Tab>x<Esc>"), { "  x" }, "<Tab> indents when nothing to accept")
  T.eq(type_in_new_buffer("iab<CR>cd<Esc>"), { "ab", "cd" }, "<CR> inserts a newline with no menu")
end)
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `tests/run.sh tests/test_completion.lua`
Expected: FAIL on `blink.cmp loaded at startup`. The test then errors indexing `opts.keymap`, which is reported as a FAIL line.

- [ ] **Step 3: Write `lua/plugins/completion.lua`**

```lua
return {
  {
    "saghen/blink.cmp",
    version = "1.*", -- prebuilt fuzzy binary; main is the breaking v2 rewrite
    lazy = false, -- its plugin/ file must register LSP capabilities before any server starts
    dependencies = { "rafamadriz/friendly-snippets" },
    opts = {
      keymap = {
        preset = "enter",
        ["<Tab>"] = {
          function()
            -- accept Copilot ghost text when one is showing (native, see ai.lua)
            return vim.lsp.inline_completion.get()
          end,
          "snippet_forward",
          "fallback",
        },
      },
      appearance = { nerd_font_variant = "mono" },
      completion = {
        list = { selection = { preselect = false, auto_insert = true } },
        documentation = { auto_show = true, auto_show_delay_ms = 200 },
        ghost_text = { enabled = false }, -- ghost text belongs to Copilot
      },
      signature = { enabled = true },
      sources = {
        default = { "lazydev", "lsp", "path", "snippets", "buffer" },
        providers = {
          lazydev = { name = "LazyDev", module = "lazydev.integrations.blink", score_offset = 100 },
        },
      },
      fuzzy = { implementation = "prefer_rust_with_warning" },
    },
    opts_extend = { "sources.default" },
  },
}
```

- [ ] **Step 4: Install and run tests**

Run: `nvim --headless "+Lazy! sync" +qa && tests/run.sh tests/test_completion.lua tests/test_lsp.lua tests/test_startup.lua`
Expected: all report `0 failed`. Check the `Lazy! sync` output: there must be no "prebuilt binary" download failure, because blink warns and falls back to Lua fuzzy matching if the binary is missing.

- [ ] **Step 5: Commit**

```bash
git add lua/plugins/completion.lua tests/test_completion.lua lazy-lock.json
git commit -m "feat: blink.cmp completion with Copilot-first Tab chain"
```

---

### Task 7: Formatting (conform) and linting (nvim-lint)

**Files:**
- Create: `lua/plugins/format-lint.lua`
- Test: `tests/test_format.lua`

**Interfaces:**
- Consumes: the formatter and linter binaries installed by mason (Task 5), the `Snacks.toggle.new` pattern (Task 2), and the fixtures `lang/Dockerfile`, `lang/sample.sh` and `ft/.github/workflows/ci.yml`.
- Produces: `vim.g.disable_autoformat` and `vim.b.disable_autoformat`, the `<leader>cf`, `<leader>uf` and `<leader>uF` maps, and the `:ConformInfo` command.

- [ ] **Step 1: Write the failing test**

`tests/test_format.lua`:

```lua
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
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `tests/run.sh tests/test_format.lua`
Expected: FAIL. `require("conform")` errors, and the error is reported as a FAIL line.

- [ ] **Step 3: Write `lua/plugins/format-lint.lua`**

```lua
local prettier = { "prettierd" }

return {
  {
    "stevearc/conform.nvim",
    event = "BufWritePre",
    cmd = "ConformInfo",
    keys = {
      {
        "<leader>cf",
        function()
          require("conform").format({ async = true })
        end,
        mode = { "n", "x" },
        desc = "Format",
      },
    },
    init = function()
      vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"
      vim.api.nvim_create_autocmd("User", {
        pattern = "VeryLazy",
        once = true,
        callback = function()
          Snacks.toggle
            .new({
              name = "Format on save (buffer)",
              get = function()
                return not vim.b.disable_autoformat
              end,
              set = function(on)
                vim.b.disable_autoformat = not on
              end,
            })
            :map("<leader>uf")
          Snacks.toggle
            .new({
              name = "Format on save (global)",
              get = function()
                return not vim.g.disable_autoformat
              end,
              set = function(on)
                vim.g.disable_autoformat = not on
              end,
            })
            :map("<leader>uF")
        end,
      })
    end,
    opts = {
      default_format_opts = { lsp_format = "fallback" },
      formatters_by_ft = {
        javascript = prettier,
        javascriptreact = prettier,
        typescript = prettier,
        typescriptreact = prettier,
        json = prettier,
        jsonc = prettier,
        yaml = prettier,
        markdown = prettier,
        python = { "ruff_organize_imports", "ruff_format" },
        go = { "goimports", "gofumpt" },
        lua = { "stylua" },
        c = { "clang-format" },
        cpp = { "clang-format" },
        sh = { "shfmt" },
        bash = { "shfmt" },
        rust = { "rustfmt" },
        cs = { "csharpier" },
        terraform = { "terraform_fmt" },
        ["terraform-vars"] = { "terraform_fmt" },
      },
      format_on_save = function(buf)
        if vim.g.disable_autoformat or vim.b[buf].disable_autoformat then
          return
        end
        return { timeout_ms = 1000 }
      end,
    },
  },
  {
    "mfussenegger/nvim-lint",
    event = { "BufReadPost", "BufNewFile", "BufWritePost" },
    config = function()
      local lint = require("lint")
      -- shellcheck runs through bashls; running it here too would duplicate diagnostics
      lint.linters_by_ft = {
        dockerfile = { "hadolint" },
        ghaction = { "actionlint" }, -- yaml.ghaction, see lua/config/filetypes.lua
      }
      local function try()
        lint.try_lint(nil, { ignore_errors = true })
      end
      vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "InsertLeave" }, {
        group = vim.api.nvim_create_augroup("lint", { clear = true }),
        callback = try,
      })
      try() -- the buffer whose event loaded this plugin
    end,
  },
}
```

- [ ] **Step 4: Install and run tests**

Run: `nvim --headless "+Lazy! sync" +qa && tests/run.sh tests/test_format.lua tests/test_startup.lua`
Expected: both report `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add lua/plugins/format-lint.lua tests/test_format.lua lazy-lock.json
git commit -m "feat: conform format-on-save with toggles and nvim-lint for Docker and workflows"
```

---

### Task 8: Git (gitsigns, diffview)

**Files:**
- Create: `lua/plugins/git.lua`
- Test: `tests/test_git.lua`

**Interfaces:**
- Consumes: `T.*`. The Snacks git maps (`<leader>gg gs gl gb gB`) already exist from Task 2.
- Produces: gitsigns buffer maps (`]h [h ]H [H`, `<leader>h*`, text object `ih`) and diffview maps (`<leader>gd gD gh gH gq`).

- [ ] **Step 1: Write the failing test**

`tests/test_git.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("git", function()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local function git(...)
    return vim.system(vim.list_extend({ "git", "-C", dir }, { ... }), { text = true }):wait()
  end
  git("init", "-q", "-b", "main")
  git("config", "user.email", "test@example.com")
  git("config", "user.name", "test")
  vim.fn.writefile({ "one", "two", "three", "four", "five", "six", "seven" }, dir .. "/a.txt")
  git("add", ".")
  git("commit", "-qm", "init")
  vim.fn.writefile({ "one", "TWO", "three", "four", "five", "six", "SEVEN" }, dir .. "/a.txt")

  vim.cmd.cd(dir)
  vim.cmd.edit(dir .. "/a.txt")
  T.ok(T.wait(15000, function()
    return vim.b.gitsigns_status_dict ~= nil
  end), "gitsigns attached")
  T.ok(T.wait(15000, function()
    return #(require("gitsigns").get_hunks() or {}) == 2
  end), "two hunks detected")

  T.check_maps({
    { "n", "]h" },
    { "n", "[h" },
    { "n", "]H" },
    { "n", "[H" },
    { { "n", "x" }, "<leader>hs" },
    { { "n", "x" }, "<leader>hr" },
    { "n", "<leader>hS" },
    { "n", "<leader>hR" },
    { "n", "<leader>hp" },
    { "n", "<leader>hb" },
    { "n", "<leader>hB" },
    { "n", "<leader>hd" },
    { { "o", "x" }, "ih" },
    { "n", "<leader>gd" },
    { "n", "<leader>gD" },
    { "n", "<leader>gh" },
    { "n", "<leader>gH" },
    { "n", "<leader>gq" },
  })

  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal ]h")
  T.ok(T.wait(3000, function()
    return vim.fn.line(".") == 2
  end), "]h jumps to the first hunk")
  vim.cmd("normal ]h")
  T.ok(T.wait(3000, function()
    return vim.fn.line(".") == 7
  end), "]h jumps to the next hunk")

  -- <leader>gd is a string-rhs lazy key (its stub would only re-feed keys), so drive the command it runs
  vim.cmd("DiffviewOpen")
  T.ok(T.wait(10000, function()
    return require("diffview.lib").get_current_view() ~= nil
  end), "DiffviewOpen opens diffview")
  vim.cmd("DiffviewClose")
end)
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `tests/run.sh tests/test_git.lua`
Expected: FAIL on `gitsigns attached` and on the map checks.

- [ ] **Step 3: Write `lua/plugins/git.lua`**

```lua
-- Compare against main, or master in repos that still use it.
local function base_branch()
  for _, b in ipairs({ "main", "master" }) do
    vim.fn.system({ "git", "rev-parse", "--verify", "--quiet", b })
    if vim.v.shell_error == 0 then
      return b
    end
  end
  return "HEAD"
end

return {
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      on_attach = function(buf)
        local gs = require("gitsigns")
        local function map(mode, lhs, rhs, desc)
          vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc })
        end
        -- stylua: ignore start
        map("n", "]h", function() gs.nav_hunk("next") end, "Next hunk")
        map("n", "[h", function() gs.nav_hunk("prev") end, "Previous hunk")
        map("n", "]H", function() gs.nav_hunk("last") end, "Last hunk")
        map("n", "[H", function() gs.nav_hunk("first") end, "First hunk")
        map("n", "<leader>hs", gs.stage_hunk, "Stage/unstage hunk")
        map("n", "<leader>hr", gs.reset_hunk, "Reset hunk")
        map("x", "<leader>hs", function() gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") }) end, "Stage lines")
        map("x", "<leader>hr", function() gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") }) end, "Reset lines")
        map("n", "<leader>hS", gs.stage_buffer, "Stage buffer")
        map("n", "<leader>hR", gs.reset_buffer, "Reset buffer")
        map("n", "<leader>hp", gs.preview_hunk_inline, "Preview hunk inline")
        map("n", "<leader>hb", function() gs.blame_line({ full = true }) end, "Blame line")
        map("n", "<leader>hB", function() gs.blame() end, "Blame buffer")
        map("n", "<leader>hd", gs.diffthis, "Diff against index")
        map({ "o", "x" }, "ih", gs.select_hunk, "Hunk")
        -- stylua: ignore end
      end,
    },
  },
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory" },
    -- stylua: ignore
    keys = {
      { "<leader>gd", "<cmd>DiffviewOpen<cr>", desc = "Diffview: uncommitted changes" },
      { "<leader>gD", function() vim.cmd("DiffviewOpen " .. base_branch() .. "...HEAD") end, desc = "Diffview: branch vs main" },
      { "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", desc = "File history" },
      { "<leader>gH", "<cmd>DiffviewFileHistory<cr>", desc = "Repo history" },
      { "<leader>gq", "<cmd>DiffviewClose<cr>", desc = "Close diffview" },
    },
    opts = {},
  },
}
```

- [ ] **Step 4: Install and run tests**

Run: `nvim --headless "+Lazy! sync" +qa && tests/run.sh tests/test_git.lua tests/test_startup.lua`
Expected: both report `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add lua/plugins/git.lua tests/test_git.lua lazy-lock.json
git commit -m "feat: gitsigns hunks and diffview"
```

---

### Task 9: Rust (rustaceanvim) and C# (roslyn.nvim)

**Files:**
- Create: `lua/plugins/lang-rust.lua`, `lua/plugins/lang-csharp.lua`
- Test: `tests/test_lang.lua`

**Interfaces:**
- Consumes: mason's `rust-analyzer` on PATH (Task 5), and mason's `roslyn` package when dotnet is present. Uses the fixtures `lang/rust/`, `lang/sample.cs` (Task 3).
- Produces: Rust buffer maps (`K`, `<leader>cx ct ce cE ck cD`) and, when roslyn attaches, the `<leader>cs` map.

- [ ] **Step 1: Write the failing test**

`tests/test_lang.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("lang", function()
  vim.cmd.edit(T.fixtures .. "/lang/rust/src/main.rs")
  local buf = vim.api.nvim_get_current_buf()
  T.ok(T.wait(60000, function()
    return #vim.lsp.get_clients({ bufnr = buf, name = "rust-analyzer" }) > 0
  end), "rust-analyzer attached via rustaceanvim")
  T.ok(vim.fn.exists(":RustLsp") == 2, ":RustLsp exists")
  T.check_maps({
    { "n", "K" },
    { "n", "<leader>cx" },
    { "n", "<leader>ct" },
    { "n", "<leader>ce" },
    { "n", "<leader>cE" },
    { "n", "<leader>ck" },
    { "n", "<leader>cD" },
  })
  T.eq(vim.fn.maparg("K", "n", false, true).buffer, 1, "Rust K is buffer-local")

  vim.cmd.edit(T.fixtures .. "/lang/sample.cs")
  local cs = vim.api.nvim_get_current_buf()
  if vim.fn.executable("dotnet") == 1 then
    T.ok(T.wait(90000, function()
      return #vim.lsp.get_clients({ bufnr = cs, name = "roslyn" }) > 0
    end), "roslyn attached")
    T.check_maps({ { "n", "<leader>cs" } })
  else
    T.ok(package.loaded["roslyn"] == nil, "roslyn.nvim inactive without dotnet")
    T.eq(vim.v.errmsg, "", "no error opening .cs without dotnet")
  end
end)
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `tests/run.sh tests/test_lang.lua`
Expected: FAIL on `rust-analyzer attached via rustaceanvim` (after the 60 s wait) and on `:RustLsp exists`.

- [ ] **Step 3: Write the specs**

`lua/plugins/lang-rust.lua`:

```lua
return {
  {
    "mrcjkb/rustaceanvim",
    version = "^9",
    lazy = false, -- the plugin lazy-loads itself on Rust buffers
    init = function()
      vim.g.rustaceanvim = {
        server = {
          on_attach = function(_, buf)
            local function map(lhs, args, desc)
              vim.keymap.set("n", lhs, function()
                vim.cmd.RustLsp(args)
              end, { buffer = buf, desc = desc })
            end
            map("K", { "hover", "actions" }, "Hover actions")
            map("<leader>cx", "runnables", "Rust runnables")
            map("<leader>ct", "testables", "Rust testables")
            map("<leader>ce", "expandMacro", "Expand macro")
            map("<leader>cE", "explainError", "Explain error")
            map("<leader>ck", "openCargo", "Open Cargo.toml")
            map("<leader>cD", "openDocs", "Open docs.rs")
          end,
        },
      }
    end,
  },
}
```

`lua/plugins/lang-csharp.lua`:

```lua
return {
  {
    "seblyng/roslyn.nvim",
    ft = "cs",
    -- roslyn needs the .NET SDK; without it the plugin stays off (spec: C# excluded until installed)
    cond = function()
      return vim.fn.executable("dotnet") == 1
    end,
    opts = {},
    init = function()
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("roslyn_keys", { clear = true }),
        callback = function(ev)
          local client = vim.lsp.get_client_by_id(ev.data.client_id)
          if client and client.name == "roslyn" then
            vim.keymap.set("n", "<leader>cs", "<cmd>Roslyn target<cr>", { buffer = ev.buf, desc = "Choose solution" })
          end
        end,
      })
    end,
  },
}
```

- [ ] **Step 4: Install and run tests**

Run: `nvim --headless "+Lazy! sync" +qa && tests/run.sh tests/test_lang.lua tests/test_startup.lua`
Expected: both report `0 failed`. Without cargo, rust-analyzer attaches but logs that it cannot load the Cargo workspace. That is expected; record it for Task 11's report.

- [ ] **Step 5: Commit**

```bash
git add lua/plugins/lang-rust.lua lua/plugins/lang-csharp.lua tests/test_lang.lua lazy-lock.json
git commit -m "feat: rustaceanvim for Rust and roslyn.nvim for C# (dotnet-gated)"
```

---

### Task 10: AI (claudecode.nvim, Copilot inline completion)

**Files:**
- Create: `lua/plugins/ai.lua`
- Test: `tests/test_ai.lua`

**Interfaces:**
- Consumes:
  - the `copilot` server, which Task 5 enables and whose binary mason installs;
  - the `<Tab>` chain from Task 6, which calls `vim.lsp.inline_completion.get()`;
  - `Snacks.toggle.new` and the explorer's `snacks_picker_list` filetype from Task 2;
  - `claude`, found on `$PATH` at `~/.local/bin/claude`.
- Produces:
  - `vim.g.copilot_inline`: `false` turns ghost text off;
  - the `<leader>a*` maps;
  - the claudecode.nvim WebSocket server, started when the plugin loads.

- [ ] **Step 1: Write the failing test**

`tests/test_ai.lua`:

```lua
local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("ai", function()
  T.check_maps({
    { "n", "<leader>ac" },
    { "n", "<leader>af" },
    { "n", "<leader>ar" },
    { "n", "<leader>aC" },
    { "n", "<leader>am" },
    { "n", "<leader>ab" },
    { "x", "<leader>as" },
    { "n", "<leader>aa" },
    { "n", "<leader>ad" },
    { "n", "<leader>ai" },
  })

  -- claudecode: loading the plugin starts its IDE WebSocket server
  require("lazy").load({ plugins = { "claudecode.nvim" } })
  T.ok(T.wait(10000, function()
    return require("claudecode").state.server ~= nil
  end), "claudecode server running")
  T.ok(vim.fn.exists(":ClaudeCodeStatus") == 2, ":ClaudeCodeStatus exists")
  T.ok(vim.fn.exists(":ClaudeCode") == 2, ":ClaudeCode exists")

  -- <leader>as in the explorer adds the file under the cursor
  Snacks.explorer()
  local list_buf
  T.wait(10000, function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].filetype == "snacks_picker_list" then
        list_buf = b
        return true
      end
    end
    return false
  end)
  T.ok(list_buf and vim.api.nvim_buf_call(list_buf, function()
    return T.has_map("n", "<leader>as")
  end), "<leader>as mapped in explorer")
  for _, p in ipairs(Snacks.picker.get({ source = "explorer" })) do
    p:close()
  end
  require("claudecode").stop()

  -- Copilot: client attaches (sign-in not needed for that) and ghost text is enabled
  vim.cmd.edit(T.fixtures .. "/lang/sample.lua")
  local buf = vim.api.nvim_get_current_buf()
  T.ok(T.wait(30000, function()
    return #vim.lsp.get_clients({ bufnr = buf, name = "copilot" }) > 0
  end), "copilot client attached")
  T.ok(vim.lsp.inline_completion.is_enabled(), "inline completion enabled")
  T.check_maps({ { "i", "<M-]>" }, { "i", "<M-[>" } })
  vim.fn.maparg("<leader>ai", "n", false, true).callback()
  T.ok(not vim.lsp.inline_completion.is_enabled(), "<leader>ai turns Copilot off")
  vim.fn.maparg("<leader>ai", "n", false, true).callback()
  T.ok(vim.lsp.inline_completion.is_enabled(), "<leader>ai turns Copilot back on")
end)
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `tests/run.sh tests/test_ai.lua`
Expected: FAIL on the `<leader>a*` map checks, then an error loading `claudecode.nvim`, which is reported as FAIL.

- [ ] **Step 3: Write `lua/plugins/ai.lua`**

```lua
-- Copilot ghost text: Neovim 0.12's native inline completion driven by copilot-language-server
-- (enabled in lsp.lua, config from nvim-lspconfig). Accepted with <Tab> via blink (completion.lua).
-- Sign in once with :LspCopilotSignIn.
local function copilot_on()
  return vim.g.copilot_inline ~= false
end

vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("copilot_inline", { clear = true }),
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not client or client.name ~= "copilot" then
      return
    end
    vim.lsp.inline_completion.enable(copilot_on())
    vim.keymap.set("i", "<M-]>", function()
      vim.lsp.inline_completion.select({ count = 1 })
    end, { buffer = ev.buf, desc = "Next Copilot suggestion" })
    vim.keymap.set("i", "<M-[>", function()
      vim.lsp.inline_completion.select({ count = -1 })
    end, { buffer = ev.buf, desc = "Previous Copilot suggestion" })
  end,
})

vim.api.nvim_create_autocmd("User", {
  pattern = "VeryLazy",
  once = true,
  callback = function()
    Snacks.toggle
      .new({
        name = "Copilot suggestions",
        get = copilot_on,
        set = function(on)
          vim.g.copilot_inline = on
          vim.lsp.inline_completion.enable(on)
        end,
      })
      :map("<leader>ai")
  end,
})

return {
  {
    "coder/claudecode.nvim",
    dependencies = { "folke/snacks.nvim" },
    opts = { terminal = { split_side = "right", split_width_percentage = 0.35 } },
    cmd = {
      "ClaudeCode", "ClaudeCodeFocus", "ClaudeCodeSelectModel", "ClaudeCodeAdd", "ClaudeCodeSend",
      "ClaudeCodeTreeAdd", "ClaudeCodeStatus", "ClaudeCodeStart", "ClaudeCodeStop", "ClaudeCodeOpen",
      "ClaudeCodeClose", "ClaudeCodeDiffAccept", "ClaudeCodeDiffDeny", "ClaudeCodeCloseAllDiffs",
    },
    keys = {
      { "<leader>ac", "<cmd>ClaudeCode<cr>", desc = "Toggle Claude" },
      { "<leader>af", "<cmd>ClaudeCodeFocus<cr>", desc = "Focus Claude" },
      { "<leader>ar", "<cmd>ClaudeCode --resume<cr>", desc = "Resume Claude" },
      { "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Continue Claude" },
      { "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Select Claude model" },
      { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add current buffer" },
      { "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "x", desc = "Send selection to Claude" },
      { "<leader>as", "<cmd>ClaudeCodeTreeAdd<cr>", desc = "Add file to Claude", ft = { "snacks_picker_list" } },
      { "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept diff" },
      { "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Deny diff" },
    },
  },
}
```

- [ ] **Step 4: Install and run tests**

Run: `nvim --headless "+Lazy! sync" +qa && tests/run.sh tests/test_ai.lua tests/test_completion.lua tests/test_startup.lua`
Expected: all report `0 failed`. Copilot suggestions themselves need `:LspCopilotSignIn`; the owner verifies them by hand in Task 11.

- [ ] **Step 5: Commit**

```bash
git add lua/plugins/ai.lua tests/test_ai.lua lazy-lock.json
git commit -m "feat: claudecode.nvim integration and native Copilot ghost text"
```

---

### Task 11: Full verification and report

**Files:**
- Create: `docs/superpowers/reports/2026-09-30-verification.md`
- Modify: `lazy-lock.json`, only if the sync changes it.

**Interfaces:**
- Consumes: everything above.
- Produces: the pass/fail report the spec's Verification section asks for.

- [ ] **Step 1: Fresh-start install check (spec verification 1)**

Run: `nvim --headless "+Lazy! sync" +qa; echo "exit=$?"`
Expected: `exit=0`.

- [ ] **Step 2: Tool install check (spec verification 2)**

Run: `nvim --headless -c "MasonToolsInstallSync" -c qa && ls ~/.local/share/nvim/mason/bin`
Expected: every name from `servers` and `tools` in `lua/plugins/lsp.lua` is present, apart from the dotnet-gated tools when dotnet is absent.

- [ ] **Step 3: Full test suite (spec verification 4, 5 and 6)**

Run: `tests/run.sh 2>&1 | tee /tmp/claude-1000/-home-danielr--config-nvim/0c54225d-6f7a-4072-8362-b20429ca3439/scratchpad/tests.log; echo "exit=${PIPESTATUS[0]}"`
Expected: `exit=0`, and every file reports `0 failed`.

- [ ] **Step 4: Health checks (spec verification 3)**

Run:

```bash
H=/tmp/claude-1000/-home-danielr--config-nvim/0c54225d-6f7a-4072-8362-b20429ca3439/scratchpad/health.txt
nvim --headless -c "checkhealth lazy mason vim.lsp nvim-treesitter snacks" -c "w! $H" -c "qa!"
grep -n "ERROR" "$H" || echo "no ERROR lines"
```

Expected: no ERROR lines, except those caused by documented external gaps (dotnet, cargo, terraform, or lazygit if the owner skipped it). Copy each remaining ERROR line into the report along with its cause.

- [ ] **Step 5: Write the report**

`docs/superpowers/reports/2026-09-30-verification.md`. Fill every cell from the actual outputs of Steps 1–4. A language is PASS only when its test lines all said `ok`.

```markdown
# Neovim config verification — 2026-09-30

| Language / area | LSP attached | Treesitter | Format on save | Lint | Result |
|---|---|---|---|---|---|
| TypeScript | vtsls | ✓/✗ | prettierd | — | PASS/FAIL |
| Python | basedpyright + ruff | | ruff | — | |
| Go | gopls | | goimports + gofumpt | — | |
| Lua | lua_ls | | stylua | — | |
| C | clangd | | clang-format | — | |
| Shell | bashls | | shfmt | shellcheck via bashls | |
| YAML / JSON / TOML | yamlls / jsonls / taplo | | prettierd / prettierd / — | — | |
| Dockerfile / Compose | dockerls / compose LS | | — | hadolint | |
| GitHub workflows | yamlls | | prettierd | actionlint | |
| Terraform | terraformls | | terraform_fmt (needs terraform) | — | |
| Helm | helm_ls | | none (by design) | — | |
| Rust | rust-analyzer | | rustfmt (needs rustup) | — | |
| C# | roslyn (needs dotnet) | | csharpier (needs dotnet) | — | |
| Claude Code | server running, :ClaudeCode* | — | — | — | |
| Copilot | client attaches; suggestions need :LspCopilotSignIn | — | — | — | |

## Health check
<ERROR lines from Step 4 with cause, or "clean">

## Not verified automatically
- Copilot suggestions (need interactive GitHub sign-in: `:LspCopilotSignIn`)
- <each absent optional tool from Task 0 and what it disables>
```

- [ ] **Step 6: Commit**

```bash
git add docs/superpowers/reports/2026-09-30-verification.md lazy-lock.json
git commit -m "docs: verification report for the Neovim config"
```

- [ ] **Step 7: Owner smoke test (manual, report back)**

Ask the owner to open `nvim` in Ghostty and check the following:
- The dashboard appears.
- `<Space>` pauses and shows the which-key menu.
- `<leader>ff` opens the picker.
- `<leader>ac` opens Claude Code in a right split.
- After `:LspCopilotSignIn`, ghost text appears in a `.ts` file and `<Tab>` accepts it.
