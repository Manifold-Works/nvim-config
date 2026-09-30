# Neovim config verification — 2026-09-30

Branch `feat/nvim-config`, NVIM v0.12.5. The full suite (`tests/run.sh`, 11 files, 362 assertions) passes with 0 failures. `Lazy! sync` and `MasonToolsInstallSync` both exit 0, and all 29 mason binaries are present.

| Language / area | LSP attached | Treesitter | Format on save | Lint | Result |
|---|---|---|---|---|---|
| TypeScript | vtsls ✓ | ✓ | prettierd ✓ | — | PASS |
| Python | basedpyright ✓ + ruff ✓ | ✓ | ruff ✓ | — | PASS |
| Go | gopls ✓ | ✓ | goimports + gofumpt ✓ | — | PASS |
| Lua | lua_ls ✓ | ✓ | stylua ✓ | — | PASS |
| C | clangd ✓ (`<leader>ch`) | ✓ | clang-format ✓ | — | PASS |
| Shell | bashls ✓ | ✓ | shfmt ✓ | shellcheck via bashls ✓ | PASS |
| YAML / JSON / TOML | yamlls ✓ / jsonls ✓ (SchemaStore) / taplo ✓ | ✓ | prettierd ✓ / prettierd ✓ / — | — | PASS |
| Dockerfile / Compose | dockerls ✓ / compose LS ✓ | ✓ | — | hadolint ✓ | PASS |
| GitHub workflows | yamlls ✓ | ✓ | prettierd | actionlint ✓ | PASS |
| Terraform | terraformls ✓ | ✓ | terraform_fmt — **not verified** (terraform absent) | — | PASS (LSP, TS) |
| Helm | helm_ls ✓ | ✓ | none, by design (prettier excluded ✓) | — | PASS |
| Rust | rust-analyzer ✓ (rustaceanvim, keymaps ✓) | ✓ | rustfmt — **not verified** (rustup absent); save without it succeeds ✓ | — | PASS (LSP, TS) |
| C# | roslyn — **not verified** (dotnet absent); plugin stays inactive, no errors ✓ | ✓ | csharpier — not verified | — | inactive by design |
| Claude Code | WebSocket server running ✓, `:ClaudeCode*` ✓, explorer `<leader>as` ✓ | — | — | — | PASS |
| Copilot | client attaches ✓, inline completion enabled ✓, `<leader>ai` toggle ✓ | — | — | — | PASS (suggestions need sign-in) |

Cross-cutting checks:
- **Clean startup.** Opening every fixture with only base tools on PATH (no go/node/tree-sitter/dotnet/cargo/terraform) prints no errors.
- **gopls without Go.** This check caught nvim-lspconfig's gopls `root_dir` throwing when `go` is missing. It is fixed by `after/lsp/gopls.lua`.

## Health check (`checkhealth lazy mason vim.lsp nvim-treesitter snacks`)
- `ERROR tree-sitter-cli not found`: the pacman package is not installed yet. Parsers were built with the upstream 0.26.9 release binary, and `:TSUpdate` needs `sudo pacman -S tree-sitter-cli`.
- `ERROR {lazygit} not installed`: `<leader>gg` needs `sudo pacman -S lazygit`.
- `ERROR` for `gs`, `tectonic`/`pdflatex` and `mmdc`: these belong to Snacks.image, which this config does not enable.
- `ERROR` about the kitty graphics protocol: this comes from Snacks.image and only appears because checkhealth ran headless. Ghostty supports the protocol.
- Warnings: optional mason language runtimes (cargo, ruby, php, julia, pip, luarocks) are absent. vim.lsp health also shows "Unknown filetype" for `helm`, `yaml.helm-values` and `yaml.gitlab`, which are defined through `vim.filetype.add` patterns. Both are cosmetic.

## Not verified automatically
- Copilot suggestions need an interactive GitHub sign-in (`:LspCopilotSignIn`).
- terraform formatting: `sudo pacman -S terraform`.
- C# (roslyn, csharpier): `sudo pacman -S dotnet-sdk`, then `:MasonToolsInstall` adds `roslyn` and `csharpier`.
- Rust formatting and cargo-backed features (runnables, testables, workspace loading): `sudo pacman -S rustup && rustup default stable`.
- lazygit UI: `sudo pacman -S lazygit`.
