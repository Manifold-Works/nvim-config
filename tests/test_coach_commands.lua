local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

T.run("coach commands", function()
  for _, cmd in ipairs({
    "Coach",
    "Hint",
    "CoachAsk",
    "CoachRun",
    "CoachPause",
    "CoachSubmit",
    "CoachImprove",
    "CoachSolutions",
    "CoachReview",
    "CoachDiscuss",
  }) do
    T.ok(vim.fn.exists(":" .. cmd) == 2, ":" .. cmd .. " exists")
  end
  T.check_maps({
    { "n", "<leader>pn" },
    { "n", "<leader>pg" },
    { "n", "<leader>ph" },
    { "n", "<leader>pa" },
    { "n", "<leader>pr" },
    { "n", "<leader>pp" },
    { "n", "<leader>ps" },
    { "n", "<leader>pd" },
    { "n", "<leader>pm" },
  })
  T.eq(
    vim.fn.getcompletion("Coach ", "cmdline"),
    { "new", "gen", "start", "resume", "menu" },
    "subcommands complete"
  )
  T.ok(vim.tbl_contains(vim.fn.getcompletion("Coach new ", "cmdline"), "python"), "languages complete")
  T.ok(vim.tbl_contains(vim.fn.getcompletion("Coach new py --", "cmdline"), "--interview"), "flag completes")

  -- dispatch: :Coach gen passes the description through
  local coach = require("coach")
  local got
  local orig = coach.gen
  coach.gen = function(opts)
    got = opts
  end
  vim.cmd("Coach gen python --interview medium sliding window")
  coach.gen = orig
  T.eq(got, { lang = "python", interview = true, description = "medium sliding window" }, ":Coach gen args")

  local notes = {}
  vim.notify = function(m)
    table.insert(notes, m)
  end
  vim.cmd("Hint")
  T.ok((notes[#notes] or ""):find("no active attempt", 1, true), ":Hint without an attempt warns")
  vim.cmd("Coach bogus")
  T.ok((notes[#notes] or ""):find("usage", 1, true), "unknown subcommand shows usage")

  -- which-key consumes opts.spec at setup; check what it registered
  local group = vim.tbl_filter(function(m)
    return m.lhs == "<leader>p" and m.group
  end, require("which-key.config").mappings)[1]
  T.eq(group and group.desc, "practice", "which-key group")
end)
