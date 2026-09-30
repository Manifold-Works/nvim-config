return {
  -- nvim-lspconfig's list plus our GitHub-workflow filetype (lua/config/filetypes.lua)
  filetypes = { "yaml", "yaml.docker-compose", "yaml.gitlab", "yaml.helm-values", "yaml.ghaction" },
  settings = {
    yaml = {
      -- SchemaStore.nvim replaces yamlls' built-in store
      schemaStore = { enable = false, url = "" },
      schemas = require("schemastore").yaml.schemas(),
    },
  },
}
