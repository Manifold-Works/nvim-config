local T = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

local function buffer(lines, ft, cursor)
  vim.cmd.enew({ bang = true })
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  if ft then
    vim.bo.filetype = ft
  end
  vim.api.nvim_win_set_cursor(0, cursor or { 1, 0 })
end

local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

T.run("editor", function()
  -- mini.surround on the gs prefix
  buffer({ "hello world" })
  vim.cmd('normal gsaiw"')
  T.eq(lines(), { '"hello" world' }, 'gsaiw" wraps word')
  vim.api.nvim_win_set_cursor(0, { 1, 2 })
  vim.cmd("normal gsr\"'")
  T.eq(lines(), { "'hello' world" }, "gsr replaces surrounding")
  vim.cmd("normal gsd'")
  T.eq(lines(), { "hello world" }, "gsd deletes surrounding")

  -- mini.ai argument, quote, function-call objects
  buffer({ "foo(bar, baz)" }, nil, { 1, 9 })
  vim.cmd("normal daa")
  T.eq(lines(), { "foo(bar)" }, "daa deletes an argument with its separator")
  buffer({ [[x = call("in quotes")]] }, nil, { 1, 0 })
  vim.cmd("normal ciqnew")
  T.eq(lines(), { [[x = call("new")]] }, "ciq changes the next quote")
  buffer({ "x = call(1) + 2" }, nil, { 1, 5 })
  vim.cmd("normal dau")
  T.eq(lines(), { "x =  + 2" }, "dau deletes a function call")

  -- treesitter-backed function object
  buffer({ "local function a()", "  return 1", "end", "", "local b = 2" }, "lua", { 2, 2 })
  vim.treesitter.get_parser(0):parse() -- a UI redraw would have parsed by now; headless never redraws
  vim.cmd("normal daf")
  T.ok(not table.concat(lines(), "\n"):find("function a"), "daf deletes the lua function")

  -- mini.pairs
  buffer({ "" })
  vim.api.nvim_feedkeys(vim.keycode("i(x<Esc>"), "tx", false)
  T.eq(lines(), { "(x)" }, "( auto-closes")

  T.check_maps({
    { { "n", "x", "o" }, "s" },
    { { "n", "x", "o" }, "S" },
    { "o", "r" },
    { { "o", "x" }, "R" },
    { "c", "<C-s>" },
  })
end)
