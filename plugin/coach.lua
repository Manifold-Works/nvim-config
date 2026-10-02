-- Coding practice with Claude as coach (see lua/coach): :Coach new|gen|start|resume|menu, :Hint,
-- :CoachAsk, :CoachRun, :CoachPause, :CoachSubmit, :CoachImprove, :CoachSolutions, :CoachReview,
-- :CoachDiscuss. Keys live under <leader>p.
local function coach()
  return require("coach")
end

local SUBS = { "new", "gen", "start", "resume", "menu" }

local function starting(list, lead)
  return vim.tbl_filter(function(s)
    return s:find(lead, 1, true) == 1
  end, list)
end

vim.api.nvim_create_user_command("Coach", function(args)
  local c = coach()
  local p = c.parse_args(args.fargs)
  if p.sub == "new" then
    c.new({ lang = p.lang, interview = p.interview })
  elseif p.sub == "gen" then
    c.gen({ lang = p.lang, interview = p.interview, description = p.rest })
  elseif p.sub == "start" then
    c.start()
  elseif p.sub == "resume" then
    c.resume()
  elseif p.sub == "menu" then
    c.menu()
  else
    vim.notify(
      "Coach: usage :Coach new|gen|start|resume|menu [lang] [--interview] [description]",
      vim.log.levels.WARN
    )
  end
end, {
  nargs = "*",
  desc = "Coding practice with Claude",
  complete = function(lead, line)
    if #vim.split(line, "%s+") <= 2 then
      return starting(SUBS, lead)
    end
    return starting(vim.list_extend({ "--interview" }, require("coach.langs").list()), lead)
  end,
})

local simple = {
  Hint = { "hint", "Coach: next hint" },
  CoachRun = { "run", "Coach: run the tests" },
  CoachPause = { "pause", "Coach: pause or resume the timer" },
  CoachSubmit = { "submit", "Coach: submit the solution" },
  CoachImprove = { "improve", "Coach: hint at improvements" },
  CoachSolutions = { "solutions", "Coach: show other solutions" },
  CoachReview = { "review", "Coach: review the submission" },
  CoachDiscuss = { "discuss", "Coach: discuss in Claude Code" },
}
for name, def in pairs(simple) do
  vim.api.nvim_create_user_command(name, function()
    coach()[def[1]]()
  end, { desc = def[2] })
end
vim.api.nvim_create_user_command("CoachAsk", function(args)
  coach().ask(args.args)
end, { nargs = "*", desc = "Coach: ask a clarifying question" })

for _, m in ipairs({
  { "<leader>pn", "<cmd>Coach new<cr>", "New problem (paste)" },
  { "<leader>pg", "<cmd>Coach gen<cr>", "Generate a problem" },
  { "<leader>ph", "<cmd>Hint<cr>", "Hint" },
  { "<leader>pa", "<cmd>CoachAsk<cr>", "Ask about the problem" },
  { "<leader>pr", "<cmd>CoachRun<cr>", "Run tests" },
  { "<leader>pp", "<cmd>CoachPause<cr>", "Pause/resume timer" },
  { "<leader>ps", "<cmd>CoachSubmit<cr>", "Submit" },
  { "<leader>pd", "<cmd>CoachDiscuss<cr>", "Discuss in Claude Code" },
  { "<leader>pm", "<cmd>Coach menu<cr>", "After-submit menu" },
}) do
  vim.keymap.set("n", m[1], m[2], { desc = m[3] })
end
