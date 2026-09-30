return {
  {
    "mrcjkb/rustaceanvim",
    version = "^9",
    lazy = false, -- the plugin lazy-loads itself on Rust buffers
    init = function()
      vim.g.rustaceanvim = {
        server = {
          on_attach = function(_, buf)
            local function map(lhs, args, desc)
              vim.keymap.set("n", lhs, function()
                vim.cmd.RustLsp(args)
              end, { buffer = buf, desc = desc })
            end
            map("K", { "hover", "actions" }, "Hover actions")
            map("<leader>cx", "runnables", "Rust runnables")
            map("<leader>ct", "testables", "Rust testables")
            map("<leader>ce", "expandMacro", "Expand macro")
            map("<leader>cE", "explainError", "Explain error")
            map("<leader>ck", "openCargo", "Open Cargo.toml")
            map("<leader>cD", "openDocs", "Open docs.rs")
          end,
        },
      }
    end,
  },
}
