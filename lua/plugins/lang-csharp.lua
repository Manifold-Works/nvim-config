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
