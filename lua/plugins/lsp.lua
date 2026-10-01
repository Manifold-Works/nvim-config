-- Servers enabled through native vim.lsp.enable (defaults come from nvim-lspconfig's lsp/*.lua,
-- overrides from after/lsp/*.lua). rust-analyzer and roslyn are started by their own plugins.
local servers = {
  "vtsls", "eslint", "basedpyright", "ruff", "gopls", "lua_ls", "clangd", "bashls", "yamlls",
  "jsonls", "dockerls", "docker_compose_language_service", "terraformls", "helm_ls", "taplo",
  "copilot",
}

-- These servers are npm packages that mason runs through node (nvm-managed here). Without node on
-- PATH each would crash with exit 127 and toast a warning per buffer, so leave them off.
local needs_node = {
  vtsls = true, eslint = true, basedpyright = true, bashls = true, yamlls = true, jsonls = true,
  dockerls = true, docker_compose_language_service = true, copilot = true,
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
  -- rename an HTML/JSX opening tag and the closing one follows
  if client:supports_method("textDocument/linkedEditingRange", ev.buf) then
    vim.lsp.linked_editing_range.enable(true, { client_id = client.id })
  end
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
      local has_node = vim.fn.executable("node") == 1
      vim.lsp.enable(vim.tbl_filter(function(name)
        return has_node or not needs_node[name]
      end, servers))
    end,
  },
  { "b0o/SchemaStore.nvim", lazy = true },
  {
    "folke/lazydev.nvim",
    ft = "lua",
    opts = { library = { { path = "${3rd}/luv/library", words = { "vim%.uv" } } } },
  },
}
