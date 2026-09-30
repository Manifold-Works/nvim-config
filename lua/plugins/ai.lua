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
