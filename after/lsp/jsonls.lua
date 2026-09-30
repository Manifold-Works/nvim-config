-- SchemaStore is a lazy plugin; lazy.nvim loads it on this require.
return {
  settings = {
    json = {
      schemas = require("schemastore").json.schemas(),
      validate = { enable = true },
    },
  },
}
