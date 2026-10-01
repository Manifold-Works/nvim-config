-- Questions for :KeyQuiz, taken from the Neovim Keymap Reference doc.
-- kind = "map":     a mapping this config defines globally (tests check it exists)
--        "lsp":     set on LspAttach, buffer-local
--        "git":     set by gitsigns in git buffers, buffer-local
--        "builtin": Neovim's own key, kept by this config
--        "edit":    an operator + text object / surround / motion combination
-- mode is the mode the keys are pressed in (n, x, o, i).
local function q(keys, what, group, kind, mode)
  return { keys = keys, what = what, group = group, kind = kind, mode = mode or "n" }
end

return {
  -- core
  q("<C-s>", "Save the file", "core", "map"),
  q("<leader>qq", "Quit everything", "core", "map"),
  q("<leader>l", "Open Lazy, the plugin manager", "core", "map"),
  q("<leader>M", "Open Mason, the tool installer", "core", "map"),
  q({ "<C-/>", "<C-_>" }, "Toggle the floating terminal", "core", "map"),
  q("<leader>xq", "Toggle the quickfix list", "core", "map"),
  q("<leader>xl", "Toggle the location list", "core", "map"),
  q("]q", "Next quickfix item", "core", "builtin"),
  q("<leader>sK", "Start this keymap quiz", "core", "map"),
  q("<leader>qs", "Restore the session for this directory", "core", "map"),
  q("<leader>ql", "Restore the last session", "core", "map"),
  q("<leader>qd", "Don't save this session on exit", "core", "map"),
  q("<leader>U", "Open the undo tree", "core", "map"),

  -- windows
  q("<C-h>", "Move to the window on the left", "windows", "map"),
  q("<C-l>", "Move to the window on the right", "windows", "map"),
  q("<C-j>", "Move to the window below", "windows", "map"),
  q("<C-k>", "Move to the window above", "windows", "map"),
  q("<leader>w-", "Split the window below", "windows", "map"),
  q("<leader>w|", "Split the window to the right", "windows", "map"),
  q("<leader>wd", "Close the window", "windows", "map"),
  q("<leader>wm", "Maximise / restore the window (zoom)", "windows", "map"),

  -- buffers
  q("<S-l>", "Next buffer", "buffers", "map"),
  q("<S-h>", "Previous buffer", "buffers", "map"),
  q("<leader>bb", "Jump to the last buffer you were in", "buffers", "map"),
  q("<leader>bd", "Close the buffer, keep the window", "buffers", "map"),
  q("<leader>bo", "Close all other buffers", "buffers", "map"),

  -- find
  q("<leader><space>", "Find any file in the project (smart)", "find", "map"),
  q({ "<leader>/", "<leader>sg" }, "Grep the whole project", "find", "map"),
  q("<leader>e", "Toggle the file explorer", "find", "map"),
  q("<leader>ff", "Find files", "find", "map"),
  q("<leader>fg", "Find git-tracked files", "find", "map"),
  q("<leader>fr", "Recent files", "find", "map"),
  q("<leader>fb", "List open buffers", "find", "map"),
  q("<leader>fc", "Files in this Neovim config", "find", "map"),
  q("<leader>fp", "Projects", "find", "map"),

  -- search
  q("<leader>sw", "Grep the word under the cursor", "search", "map"),
  q("<leader>sb", "Search lines in the current buffer", "search", "map"),
  q("<leader>ss", "Symbols in this file (LSP)", "search", "map"),
  q("<leader>sS", "Symbols in the whole workspace (LSP)", "search", "map"),
  q("<leader>sd", "Diagnostics for the whole project", "search", "map"),
  q("<leader>sD", "Diagnostics for this buffer", "search", "map"),
  q("<leader>sh", "Search help pages", "search", "map"),
  q("<leader>sk", "Search keymaps", "search", "map"),
  q("<leader>sc", "Command history", "search", "map"),
  q("<leader>sm", "Marks", "search", "map"),
  q("<leader>su", "Undo history", "search", "map"),
  q("<leader>sr", "Resume the last picker", "search", "map"),
  q("<leader>st", "List TODO / FIXME comments", "search", "map"),
  q("<leader>sR", "Search and replace across the project", "search", "map"),
  q("<leader>n", "Notification history", "search", "map"),

  -- code / LSP
  q("gd", "Go to definition", "code", "lsp"),
  q("gD", "Go to declaration", "code", "lsp"),
  q("gr", "Find references", "code", "lsp"),
  q("gI", "Go to implementation", "code", "lsp"),
  q("gy", "Go to type definition", "code", "lsp"),
  q("K", "Hover documentation", "code", "builtin"),
  q("gK", "Signature help", "code", "lsp"),
  q("<C-k>", "Signature help while typing", "code", "lsp", "i"),
  q("<leader>ca", "Code action (quick fixes, refactors)", "code", "lsp"),
  q("<leader>cr", "Rename the symbol across the project", "code", "lsp"),
  q("<leader>cR", "Rename the current file", "code", "lsp"),
  q("<leader>cf", "Format the file", "code", "map"),
  q("<leader>co", "Organise imports", "code", "lsp"),
  q("<leader>cd", "Show the diagnostic on this line", "code", "map"),
  q("<leader>cl", "LSP status", "code", "lsp"),
  q("]d", "Next diagnostic", "code", "builtin"),
  q("]e", "Next error", "code", "map"),
  q("[e", "Previous error", "code", "map"),
  q("]w", "Next warning", "code", "map"),
  q("]]", "Next use of the word under the cursor", "code", "map"),
  q("[[", "Previous use of the word under the cursor", "code", "map"),

  -- git (repo)
  q("<leader>gg", "Open lazygit", "git", "map"),
  q("<leader>gd", "Diffview: all uncommitted changes", "git", "map"),
  q("<leader>gD", "Diffview: this branch against main", "git", "map"),
  q("<leader>gh", "History of the current file", "git", "map"),
  q("<leader>gH", "History of the whole repo", "git", "map"),
  q("<leader>gq", "Close diffview", "git", "map"),
  q("<leader>gs", "Git status picker", "git", "map"),
  q("<leader>gl", "Git log picker", "git", "map"),
  q("<leader>gb", "Switch branch", "git", "map"),
  q("<leader>gB", "Open this file on GitHub", "git", "map"),

  -- git hunks
  q("]h", "Next hunk", "hunks", "git"),
  q("[h", "Previous hunk", "hunks", "git"),
  q("<leader>hs", "Stage the hunk", "hunks", "git"),
  q("<leader>hr", "Reset the hunk", "hunks", "git"),
  q("<leader>hS", "Stage the whole buffer", "hunks", "git"),
  q("<leader>hp", "Preview the hunk inline", "hunks", "git"),
  q("<leader>hb", "Blame this line", "hunks", "git"),
  q("<leader>hB", "Blame the whole buffer", "hunks", "git"),
  q("<leader>hd", "Diff this file against the index", "hunks", "git"),
  q("dih", "Delete the git hunk under the cursor", "hunks", "edit"),

  -- AI
  q("<leader>ac", "Toggle the Claude Code split", "ai", "map"),
  q("<leader>af", "Focus the Claude Code split", "ai", "map"),
  q("<leader>ar", "Resume a past Claude conversation", "ai", "map"),
  q("<leader>aC", "Continue the most recent Claude conversation", "ai", "map"),
  q("<leader>am", "Choose the Claude model", "ai", "map"),
  q("<leader>ab", "Add the current buffer to Claude's context", "ai", "map"),
  q("<leader>as", "Send the selection to Claude", "ai", "map", "x"),
  q("<leader>aa", "Accept Claude's proposed diff", "ai", "map"),
  q("<leader>ad", "Deny Claude's proposed diff", "ai", "map"),
  q("<leader>ai", "Turn Copilot suggestions on / off", "ai", "map"),

  -- editing: jumps, text objects, surround, structure
  q("s", "Jump anywhere on screen (flash)", "edit", "map"),
  q("S", "Select a treesitter node by label (flash)", "edit", "map"),
  q("daf", "Delete a whole function", "edit", "edit"),
  q("cif", "Rewrite a function's body", "edit", "edit"),
  q("yaa", "Yank an argument with its comma", "edit", "edit"),
  q("ciq", "Change inside the nearest quotes", "edit", "edit"),
  q("cinq", "Change inside the NEXT quotes on the line", "edit", "edit"),
  q("dib", "Delete inside the nearest brackets", "edit", "edit"),
  q("gsaiw\"", "Wrap the word in double quotes", "edit", "edit"),
  q("gsd(", "Delete the surrounding parentheses", "edit", "edit"),
  q("gsr'\"", "Swap surrounding single quotes for double", "edit", "edit"),
  q("gcc", "Toggle comment on this line", "edit", "builtin"),
  q("gco", "Add a comment line below", "edit", "map"),
  q("<M-j>", "Move the line down", "edit", "map"),
  q("]f", "Next function start", "edit", "map"),
  q("[f", "Previous function start", "edit", "map"),
  q("]c", "Next class", "edit", "map"),
  q("]a", "Next argument", "edit", "map"),
  q("za", "Toggle the fold under the cursor", "edit", "builtin"),
  q("zR", "Open every fold", "edit", "builtin"),
  q("zM", "Close every fold", "edit", "builtin"),

  -- UI toggles
  q("<leader>uf", "Toggle format on save for this buffer", "ui", "map"),
  q("<leader>uF", "Toggle format on save everywhere", "ui", "map"),
  q("<leader>ud", "Toggle diagnostics", "ui", "map"),
  q("<leader>uh", "Toggle inlay hints", "ui", "map"),
  q("<leader>uw", "Toggle line wrap", "ui", "map"),
  q("<leader>us", "Toggle spell check", "ui", "map"),
  q("<leader>ul", "Toggle line numbers", "ui", "map"),
  q("<leader>uL", "Toggle relative line numbers", "ui", "map"),
  q("<leader>uc", "Toggle conceal", "ui", "map"),
  q("<leader>uT", "Toggle treesitter highlighting", "ui", "map"),
  q("<leader>ub", "Toggle dark / light background", "ui", "map"),
  q("<leader>uz", "Toggle zen mode", "ui", "map"),
  q("<leader>un", "Dismiss all notifications", "ui", "map"),
  q("<leader>um", "Toggle markdown rendering", "ui", "map"),
}
