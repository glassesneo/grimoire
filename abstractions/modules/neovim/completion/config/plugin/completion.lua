vim.api.nvim_create_autocmd({ "InsertEnter", "CmdlineEnter" }, {
  group = vim.api.nvim_create_augroup("grimoire.completion.load", { clear = true }),
  once = true,
  callback = function ()
    for _, plugin in ipairs({
      "blink.lib",
      "blink.cmp",
      "blink-ripgrep.nvim",
      "colorful-menu.nvim",
      "friendly-snippets",
    }) do
      vim.cmd.packadd(plugin)
    end
    require("blink.cmp").setup({
      completion = {
        menu = {
          draw = {
            columns = { { "kind_icon" }, { "label", gap = 1 } },
            components = {
              label = {
                text = function (ctx)
                  return require("colorful-menu").blink_components_text(ctx)
                end,
                highlight = function (ctx)
                  return require("colorful-menu").blink_components_highlight(ctx)
                end,
              },
            },
          },
        },
      },
      sources = {
        default = { "lsp", "path", "snippets", "buffer", "ripgrep" },
        providers = {
          buffer = {
            opts = {
              get_bufnrs = function ()
                return { vim.api.nvim_get_current_buf() }
              end,
            },
          },
          ripgrep = {
            module = "blink-ripgrep",
            name = "Ripgrep",
          },
        },
      },
      cmdline = {
        keymap = {
          preset = "cmdline",
          ["<CR>"] = { "accept_and_enter", "fallback" },
        },
        completion = {
          menu = { auto_show = true },
          list = { selection = { preselect = false } },
          ghost_text = { enabled = true },
        },
      },
    })
  end,
})
