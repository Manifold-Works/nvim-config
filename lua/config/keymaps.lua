-- Keymaps that need no plugin. Plugin keymaps live in their plugin's spec file.
local map = vim.keymap.set

map({ "n", "i", "x", "s" }, "<C-s>", "<cmd>w<cr><esc>", { desc = "Save file" })
map("n", "<Esc>", "<cmd>nohlsearch<cr><esc>", { desc = "Clear search highlight" })

map("n", "<M-j>", "<cmd>execute 'move .+' . v:count1<cr>==", { desc = "Move line down" })
map("n", "<M-k>", "<cmd>execute 'move .-' . (v:count1 + 1)<cr>==", { desc = "Move line up" })
map("x", "<M-j>", ":<C-u>execute \"'<,'>move '>+\" . v:count1<cr>gv=gv", { desc = "Move selection down" })
map("x", "<M-k>", ":<C-u>execute \"'<,'>move '<-\" . (v:count1 + 1)<cr>gv=gv", { desc = "Move selection up" })

map("x", "<", "<gv", { desc = "Indent left" })
map("x", ">", ">gv", { desc = "Indent right" })
map("n", "n", "nzzzv", { desc = "Next match" })
map("n", "N", "Nzzzv", { desc = "Previous match" })

-- gcc / gc{motion} are built in; these add a fresh comment line.
map("n", "gco", "o<esc>Vcx<esc><cmd>normal gcc<cr>fxa<bs>", { desc = "Add comment below" })
map("n", "gcO", "O<esc>Vcx<esc><cmd>normal gcc<cr>fxa<bs>", { desc = "Add comment above" })

for _, dir in ipairs({ "h", "j", "k", "l" }) do
  local key = "<C-" .. dir .. ">"
  map("n", key, "<C-w>" .. dir, { desc = "Go to window " .. dir })
  -- floating terminals (lazygit, the snacks terminal) keep the key for the program running in them
  map("t", key, function()
    return vim.api.nvim_win_get_config(0).relative ~= "" and key or "<cmd>wincmd " .. dir .. "<cr>"
  end, { expr = true, desc = "Go to window " .. dir })
end
map("n", "<C-Up>", "<cmd>resize +2<cr>", { desc = "Increase height" })
map("n", "<C-Down>", "<cmd>resize -2<cr>", { desc = "Decrease height" })
map("n", "<C-Left>", "<cmd>vertical resize -2<cr>", { desc = "Decrease width" })
map("n", "<C-Right>", "<cmd>vertical resize +2<cr>", { desc = "Increase width" })
map("n", "<leader>w-", "<C-w>s", { desc = "Split below" })
map("n", "<leader>w|", "<C-w>v", { desc = "Split right" })
map("n", "<leader>wd", "<C-w>c", { desc = "Close window" })

map("n", "<S-h>", "<cmd>bprevious<cr>", { desc = "Previous buffer" })
map("n", "<S-l>", "<cmd>bnext<cr>", { desc = "Next buffer" })
map("n", "<leader>bb", "<cmd>e #<cr>", { desc = "Last buffer" })

map("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Leave terminal mode" })

map("n", "<leader>xq", function()
  local open = vim.fn.getqflist({ winid = 0 }).winid ~= 0
  vim.cmd(open and "cclose" or "copen")
end, { desc = "Toggle quickfix list" })
map("n", "<leader>xl", function()
  local open = vim.fn.getloclist(0, { winid = 0 }).winid ~= 0
  local ok, err = pcall(vim.cmd, open and "lclose" or "lopen")
  if not ok then
    vim.notify(err, vim.log.levels.WARN)
  end
end, { desc = "Toggle location list" })

local function diag_jump(count, severity)
  return function()
    vim.diagnostic.jump({ count = count, severity = severity })
  end
end
map("n", "<leader>cd", vim.diagnostic.open_float, { desc = "Line diagnostics" })
map("n", "]e", diag_jump(1, vim.diagnostic.severity.ERROR), { desc = "Next error" })
map("n", "[e", diag_jump(-1, vim.diagnostic.severity.ERROR), { desc = "Previous error" })
map("n", "]w", diag_jump(1, vim.diagnostic.severity.WARN), { desc = "Next warning" })
map("n", "[w", diag_jump(-1, vim.diagnostic.severity.WARN), { desc = "Previous warning" })

map("n", "<leader>U", function()
  vim.cmd.packadd("nvim.undotree") -- ships with Neovim 0.12, off by default
  vim.cmd("Undotree")
end, { desc = "Undo tree" })

map("n", "<leader>l", "<cmd>Lazy<cr>", { desc = "Lazy" })
map("n", "<leader>qq", "<cmd>qa<cr>", { desc = "Quit all" })

-- Drop Neovim 0.12's global gr* LSP defaults so `gr` (references, set on LspAttach) fires without waiting.
for _, lhs in ipairs({ "grn", "grr", "gri", "grt", "grx" }) do
  pcall(vim.keymap.del, "n", lhs)
end
pcall(vim.keymap.del, { "n", "x" }, "gra")
