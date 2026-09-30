local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local function attached(buf, name)
  return T.wait(tonumber(vim.env.LSP_WAIT or 45000), function()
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
