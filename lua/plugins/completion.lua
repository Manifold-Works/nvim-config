return {
  {
    "saghen/blink.cmp",
    version = "1.*", -- prebuilt fuzzy binary; main is the breaking v2 rewrite
    lazy = false, -- its plugin/ file must register LSP capabilities before any server starts
    dependencies = { "rafamadriz/friendly-snippets" },
    opts = {
      keymap = {
        preset = "enter",
        ["<Tab>"] = {
          function()
            -- accept Copilot ghost text when one is showing (native, see ai.lua)
            return vim.lsp.inline_completion.get()
          end,
          "snippet_forward",
          "fallback",
        },
      },
      appearance = { nerd_font_variant = "mono" },
      completion = {
        list = { selection = { preselect = false, auto_insert = true } },
        documentation = { auto_show = true, auto_show_delay_ms = 200 },
        ghost_text = { enabled = false }, -- ghost text belongs to Copilot
      },
      signature = { enabled = true },
      sources = {
        default = { "lazydev", "lsp", "path", "snippets", "buffer" },
        providers = {
          lazydev = { name = "LazyDev", module = "lazydev.integrations.blink", score_offset = 100 },
        },
      },
      fuzzy = { implementation = "prefer_rust_with_warning" },
    },
    opts_extend = { "sources.default" },
  },
}
