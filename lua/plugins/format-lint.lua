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
        -- rust-analyzer / terraformls format by shelling out to the same tools, so never fall back to them
        rust = { "rustfmt", lsp_format = "never" },
        cs = { "csharpier" },
        terraform = { "terraform_fmt", lsp_format = "never" },
        ["terraform-vars"] = { "terraform_fmt", lsp_format = "never" },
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
      -- FileType: the BufReadPost that loads this plugin fires before the filetype is detected
      vim.api.nvim_create_autocmd({ "FileType", "BufReadPost", "BufWritePost", "InsertLeave" }, {
        group = vim.api.nvim_create_augroup("lint", { clear = true }),
        callback = try,
      })
      try() -- the buffer whose event loaded this plugin
    end,
  },
}
