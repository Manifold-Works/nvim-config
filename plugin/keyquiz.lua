-- :KeyQuiz [group] — practise this config's keymaps (see lua/keyquiz).
vim.api.nvim_create_user_command("KeyQuiz", function(args)
  require("keyquiz").start({ group = args.args ~= "" and args.args or nil })
end, {
  nargs = "?",
  desc = "Keymap quiz",
  complete = function()
    return require("keyquiz").groups()
  end,
})

vim.keymap.set("n", "<leader>sK", "<cmd>KeyQuiz<cr>", { desc = "Keymap quiz" })
