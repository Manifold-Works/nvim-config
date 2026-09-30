-- nvim-lspconfig's gopls root_dir shells out to `go env`, which throws when go is not installed.
-- gopls is useless without go, so in that case never resolve a root (the server is not started).
if vim.fn.executable("go") == 0 then
  return { root_dir = function() end }
end
return {}
