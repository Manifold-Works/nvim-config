# Neovim 0.12 Config — Design

Date: 2026-09-30 · Target: NVIM v0.12.5, Ghostty, CachyOS

## Intent

A hand-built, modular, "clean IDE-lite" config the owner understands file by file.
Daily-driver for TS/JS, Python, Go, Lua, C, shell, Rust, C#, DevOps files, with solid git tooling.

**Success criteria**
- Fresh start installs all plugins and tools with no errors.
- Opening a file in each language attaches the right LSP, gives completion, highlights via treesitter, and formats on save.
- `:checkhealth` clean for lazy, mason, vim.lsp, nvim-treesitter (except documented external gaps).

**Assumptions (owner may override):** leader = `<Space>`, local leader = `\`; LazyVim-style key mnemonics.

## Layout

```
init.lua                    leader keys, require config.*
lua/config/options.lua      vim.opt settings
lua/config/keymaps.lua      non-plugin keymaps
lua/config/autocmds.lua     yank highlight, restore cursor, trim etc.
lua/config/lazy.lua         lazy.nvim bootstrap + setup({ import = "plugins" })
lua/plugins/ui.lua          kanagawa, lualine, which-key
lua/plugins/snacks.lua      picker, explorer, notifier, indent, lazygit, dashboard
lua/plugins/editor.lua      mini.ai/surround/pairs, flash
lua/plugins/treesitter.lua  nvim-treesitter (main) + textobjects
lua/plugins/lsp.lua         mason, mason-tool-installer, lspconfig, lazydev, LspAttach keymaps
lua/plugins/completion.lua  blink.cmp (+ friendly-snippets)
lua/plugins/format-lint.lua conform.nvim, nvim-lint
lua/plugins/git.lua         gitsigns, diffview
lua/plugins/lang-rust.lua   rustaceanvim
lua/plugins/lang-csharp.lua roslyn.nvim
lua/plugins/ai.lua          claudecode.nvim, Copilot inline completion
lsp/<server>.lua            per-server overrides via native vim.lsp.config
lazy-lock.json              committed plugin lockfile
```

Each plugin file owns one concern; cross-file coupling is limited to blink.cmp capabilities (handled automatically by blink on 0.11+) and which-key group labels.

## Language support

- **LSP**: native `vim.lsp.config` / `vim.lsp.enable`; nvim-lspconfig supplies default server configs; mason + mason-tool-installer install binaries.
- **Servers**: vtsls, eslint, basedpyright, ruff, gopls, lua_ls (+ lazydev), clangd, bashls, yamlls, jsonls (+ SchemaStore), dockerls, docker_compose_language_service, terraformls, helm_ls, taplo. Rust via rustaceanvim (rust-analyzer). C# via roslyn.nvim.
- **Completion**: blink.cmp with LSP, path, snippets, buffer sources; lazydev source for Lua.
- **Treesitter**: `main` branch; parsers installed for all languages above plus markdown, vim, vimdoc, query, regex, diff, gitcommit, git_rebase, dockerfile, hcl/terraform, helm, toml, json, yaml. Highlight + indent enabled via FileType autocmd. Requires `tree-sitter` CLI.
- **Format on save (conform)**: prettierd (TS/JS/JSON/YAML/MD), ruff_format + ruff_organize_imports, goimports + gofumpt, stylua, clang-format, shfmt, rustfmt, csharpier, terraform_fmt. Toggle via `<leader>uf`.
- **Lint (nvim-lint)**: shellcheck (via bashls too), hadolint, actionlint (GitHub workflow files).

## UI / editor

- kanagawa (wave), lualine, which-key.
- snacks.nvim: picker (`<leader>ff` files, `<leader>/` grep, `<leader>fb` buffers, `<leader>fr` recent, `<leader>sd` diagnostics, `<leader>ss` symbols), explorer (`<leader>e`), notifier, indent, lazygit (`<leader>gg`), dashboard.
- mini.ai, mini.surround (`gs` prefix), mini.pairs, flash (`s`/`S`).

## Claude Code integration

claudecode.nvim (`coder/claudecode.nvim`) — speaks the same IDE protocol as the official VS Code/JetBrains extensions, so `claude` (present at `~/.local/bin/claude`) running in a snacks terminal split sees the current file/selection and proposes edits as native Neovim diffs. Uses the existing Claude Code plan; no API key.

Keymaps (`<leader>a` group "AI"): `<leader>ac` toggle Claude, `<leader>af` focus, `<leader>ar` resume, `<leader>ab` add current buffer, `<leader>as` send selection (visual) / add file (explorer), `<leader>aa` accept diff, `<leader>ad` deny diff.

## Copilot inline completion

Native Neovim 0.12 `vim.lsp.inline_completion` driven by `copilot-language-server` (installed by mason, default config from nvim-lspconfig's `copilot`). No copilot.lua/copilot.vim plugin. Requires a GitHub Copilot account (free tier works) and node (present).

- Sign in once with `:LspCopilotSignIn` (device-code flow in browser).
- Ghost text enabled on LspAttach for the copilot client.
- `<Tab>` in insert mode: accept Copilot suggestion if one is visible, else blink.cmp snippet-forward, else literal Tab (wired as the first entry in blink's `<Tab>` keymap so the two never fight).
- `<M-]>` / `<M-[>` cycle suggestions; `<leader>ai` toggle inline completion globally.
- Copilot is not added as a blink.cmp source — ghost text only, completion menu stays LSP/snippets/path/buffer.

## Git

gitsigns (`]h`/`[h`, `<leader>hs` stage, `<leader>hr` reset, `<leader>hb` blame line), diffview (`<leader>gd`, `<leader>gh` file history), lazygit via snacks.

## Keymaps

The full keymap set is defined in the Neovim Keymap Reference doc (https://claude.ai/code/artifact/54a76e9a-393f-4e29-a7f6-780653628777), which is the source of truth for implementation. Notable choices: leader-prefix groups f/s/c/g/h/a/b/w/x/u/q; LSP maps set on LspAttach (`gd`, `gr` nowait, `gI`, `gy`, `K`, `<leader>c*`) with 0.12's `gr*` defaults removed; blink.cmp `<CR>` accepts; `<C-s>` saves, so insert-mode signature help moves to `<C-k>`.

## External dependencies

| Need | Status | Action |
|---|---|---|
| git, rg, fd, fzf, node/npm, python3, go, gcc, make | present | — |
| tree-sitter CLI | missing | `npm i -g tree-sitter-cli` (Claude can run) |
| lazygit | missing | `sudo pacman -S lazygit` (owner runs) |
| .NET SDK | **missing** | `sudo pacman -S dotnet-sdk` (owner runs); until then C# LSP/csharpier stay inactive and are excluded from verification |
| GitHub Copilot account | unknown | owner signs in via `:LspCopilotSignIn`; excluded from automated verification (needs interactive auth) |
| cargo/rustup | missing | rust-analyzer via mason works standalone; rustfmt needs rustup toolchain — Rust formatting excluded from verification until installed |

## Error handling

- lazy.nvim bootstrap reports clone failures and exits cleanly.
- mason-tool-installer failures surface as notifications; config never hard-errors when a binary is missing (conform/nvim-lint skip unavailable tools; `vim.lsp.enable` only fails on attach).
- C#/Rust plugin specs guard on executable presence (`dotnet`, `cargo`) where required.

## Verification

1. `nvim --headless "+Lazy! sync" +qa` exits 0.
2. Headless wait for mason-tool-installer completion; list installed packages.
3. `:checkhealth` for lazy, mason, vim.lsp, nvim-treesitter, snacks — capture output.
4. copilot-language-server installed and `copilot` client attaches to a buffer (suggestions themselves need sign-in, verified manually by owner).
5. claudecode.nvim loads, `:ClaudeCode` command exists, and its WebSocket server starts (`:ClaudeCodeStatus`).
6. For each sample file (ts, py, go, lua, c, sh, yaml, Dockerfile, tf, rs): headless open, wait, assert expected client attached and treesitter active; run format and check file changed for a deliberately misformatted input.
7. Report pass/fail per language, honestly.

## Out of scope (YAGNI)

DAP/debugger, test runner, bufferline, file-tree sidebar, AI chat panels other than Claude Code, sessions. Can be added later as separate plugin files.
