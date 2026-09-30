return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false, -- does not support lazy-loading
    build = ":TSUpdate",
    opts = {
      parsers = {
        "bash", "c", "c_sharp", "diff", "dockerfile", "git_rebase", "gitcommit", "gitignore",
        "go", "gomod", "gosum", "hcl", "helm", "javascript", "jsdoc", "json", "json5", "lua",
        "luadoc", "markdown", "markdown_inline", "printf", "python", "query", "regex", "rust",
        "terraform", "toml", "tsx", "typescript", "vim", "vimdoc", "yaml",
      },
    },
    config = function(_, opts)
      if vim.fn.executable("tree-sitter") == 1 then
        require("nvim-treesitter").install(opts.parsers) -- async; a no-op once installed
      else
        vim.notify("tree-sitter CLI not found; parsers not installed (sudo pacman -S tree-sitter-cli)", vim.log.levels.WARN)
      end

      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("treesitter_start", { clear = true }),
        callback = function(ev)
          -- get_lang also resolves compound filetypes such as yaml.docker-compose -> yaml
          local lang = vim.treesitter.language.get_lang(ev.match)
          if not lang then
            return
          end
          local ok, added = pcall(vim.treesitter.language.add, lang)
          if not (ok and added) then
            return
          end
          vim.treesitter.start(ev.buf, lang)
          vim.wo[0][0].foldmethod = "expr"
          vim.wo[0][0].foldexpr = "v:lua.vim.treesitter.foldexpr()"
          if vim.treesitter.query.get(lang, "indents") then
            vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },
  {
    -- pins the enclosing function/class signature at the top while scrolling through it
    "nvim-treesitter/nvim-treesitter-context",
    event = "VeryLazy",
    opts = { mode = "cursor", max_lines = 3 },
  },
  {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main",
    event = "VeryLazy",
    opts = { move = { set_jumps = true } },
    config = function(_, opts)
      require("nvim-treesitter-textobjects").setup(opts)
      local move = require("nvim-treesitter-textobjects.move")
      local function map(lhs, fn, query, desc, keep_diff)
        vim.keymap.set({ "n", "x", "o" }, lhs, function()
          if keep_diff and vim.wo.diff then
            return vim.cmd.normal({ lhs, bang = true })
          end
          move[fn](query, "textobjects")
        end, { desc = desc })
      end
      map("]f", "goto_next_start", "@function.outer", "Next function")
      map("[f", "goto_previous_start", "@function.outer", "Previous function")
      map("]c", "goto_next_start", "@class.outer", "Next class", true)
      map("[c", "goto_previous_start", "@class.outer", "Previous class", true)
      map("]a", "goto_next_start", "@parameter.inner", "Next argument")
      map("[a", "goto_previous_start", "@parameter.inner", "Previous argument")
    end,
  },
}
