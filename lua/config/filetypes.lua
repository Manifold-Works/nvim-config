-- Filetype refinements that LSP servers and linters key on.
local function in_chart(path)
  return vim.fs.root(path, "Chart.yaml") ~= nil
end

vim.filetype.add({
  filename = {
    ["docker-compose.yml"] = "yaml.docker-compose",
    ["docker-compose.yaml"] = "yaml.docker-compose",
    ["compose.yml"] = "yaml.docker-compose",
    ["compose.yaml"] = "yaml.docker-compose",
  },
  pattern = {
    [".*/%.github/workflows/.*%.ya?ml"] = "yaml.ghaction",
    [".*/templates/.*%.ya?ml"] = function(path)
      return in_chart(path) and "helm" or nil
    end,
    [".*/templates/.*%.tpl"] = function(path)
      return in_chart(path) and "helm" or nil
    end,
    [".*/values.*%.ya?ml"] = function(path)
      return in_chart(path) and "yaml.helm-values" or nil
    end,
  },
})
