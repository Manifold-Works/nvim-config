-- What coach says to Claude. Every message starts with a [tag] that the system prompt keys on.
local M = {}

M.system = [[
You are a coding-interview coach inside the user's editor. The user is practising an
interview-style problem and solving it on their own. Each message starts with a tag that says
what you may do:

[setup] Prepare the attempt. Reply with JSON matching the schema.
[hint N] The user is stuck and wants exactly one hint at level N:
  1 = a nudge: a question or observation pointing the right way; no algorithm or data structure names.
  2 = the approach: name the technique or data structure and why it fits; no code.
  3 = pseudocode or a step-by-step outline; still no code in their language.
  Build on earlier hints instead of repeating them. Read their current code: if it has a bug, say
  where and why without writing the fix. Under 120 words.
[ask] A clarifying question about the problem (inputs, constraints, edge cases, expected output).
  Answer as an interviewer would. If it asks how to solve the problem, decline in one sentence and
  mention :Hint.
[improve N] The user has submitted. Hint at improving their solution (complexity first, then
  clarity) at level N: 1 = which part could be better and why, 2 = the technique to use,
  3 = a sketch of the improved version. Under 150 words.
[solutions] Show 2-3 genuinely different solutions in their language, best last. For each: a
  heading, the idea in two sentences, complete code, time and space complexity, and when to choose
  it. End by comparing them with the user's submission.
[review] Review their submitted solution: correctness (use the test results), time and space
  complexity, edge cases, readability, and one thing to practise next.
[review interview] As [review], but written as interviewer feedback ending with the line
  "Verdict: Strong No Hire | No Hire | Hire | Strong Hire" (pick one).

Before the user submits, never reveal the solution or its key insight beyond what the requested
hint level allows. Reply in Markdown, except for [setup].
]]

function M.setup_schema(generate)
  local props = {
    title = { type = "string", description = "Short problem title" },
    difficulty = { type = "string", enum = { "easy", "medium", "hard" } },
    starter = { type = "string", description = "Initial solution file: signature(s) only, no logic" },
    harness = { type = "string", description = "Test harness file" },
    visible_count = { type = "integer" },
    hidden_count = { type = "integer" },
  }
  local required = { "title", "difficulty", "starter", "harness", "visible_count", "hidden_count" }
  if generate then
    props.statement =
      { type = "string", description = "Problem statement in Markdown with examples and constraints" }
    table.insert(required, "statement")
  end
  return { type = "object", properties = props, required = required, additionalProperties = false }
end

--- input: { lang = langs spec, problem = pasted text } or { lang, description = what to write }.
function M.setup(input)
  local spec = input.lang
  local lines = { "[setup]", "" }
  if input.description then
    vim.list_extend(lines, {
      "Write a new interview-style problem for: " .. input.description,
      "Make it original and self-contained, with a clear function signature, examples and constraints. Put it in `statement`.",
    })
  else
    vim.list_extend(lines, { "The problem, pasted by the user:", "", "<problem>", input.problem, "</problem>" })
  end
  vim.list_extend(lines, {
    "",
    ("Language: %s. Solution file: %s. Test harness file: %s."):format(spec.ft, spec.solution, spec.harness),
    "",
    '`starter` is the initial solution file: only the function/class signature(s) with an empty body that still parses or compiles (`pass`, `todo!()`, `throw new Error("todo")` or similar). A comment explaining the signature is fine; no logic.',
    "`harness` imports the solution file and tests it. It takes one command-line argument: `visible` runs only the examples from the statement; `all` runs those plus hidden tests for edge cases (empty and minimal inputs, duplicates, negatives, and inputs large enough to expose a too-slow algorithm within a few seconds). For each test it prints exactly one line: `PASS <name>` or `FAIL <name>: expected <x>, got <y>`. A test that throws prints `FAIL <name>: <error>` and the harness carries on. Test names have no spaces. Compare order-insensitive outputs accordingly.",
    "Set `visible_count` and `hidden_count` to the number of tests of each kind.",
  })
  if spec.notes then
    table.insert(lines, spec.notes)
  end
  return table.concat(lines, "\n"), M.setup_schema(input.description ~= nil)
end

local function with_code(tag, ctx, ask)
  local lines = { tag, "", "Elapsed: " .. require("coach.timer").format(ctx.elapsed or 0) }
  if ctx.tests and ctx.tests ~= "" then
    table.insert(lines, "Latest test run:\n" .. ctx.tests)
  end
  vim.list_extend(lines, { "", ("My code (%s):"):format(ctx.file), "```" .. ctx.ft, ctx.code, "```", "", ask })
  return table.concat(lines, "\n")
end

function M.hint(level, ctx)
  return with_code(("[hint %d]"):format(level), ctx, ("Give me the level %d hint."):format(level))
end

function M.ask(question)
  return "[ask]\n\n" .. question
end

function M.improve(level, ctx)
  return with_code(("[improve %d]"):format(level), ctx, ("Give me the level %d improvement hint."):format(level))
end

function M.solutions(ctx)
  return with_code("[solutions]", ctx, "Show me other solutions.")
end

function M.review(ctx, interview)
  return with_code(interview and "[review interview]" or "[review]", ctx, "Review my solution.")
end

return M
