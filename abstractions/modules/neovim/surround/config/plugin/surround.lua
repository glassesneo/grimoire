vim.keymap.set({ "n", "x" }, "s", "<Nop>")

local function setup()
  vim.cmd.packadd("nvim-surround")
  require("nvim-surround").setup()
  vim.keymap.set("n", "sa", "<Plug>(nvim-surround-normal)", { desc = "Add surround" })
  vim.keymap.set("n", "sx", "<Plug>(nvim-surround-delete)", { desc = "Remove surround" })
  vim.keymap.set("n", "sc", "<Plug>(nvim-surround-change)", { desc = "Change surround" })
  vim.keymap.set("x", "sa", "<Plug>(nvim-surround-visual)", { desc = "Surround selection" })
end

if vim.v.vim_did_enter == 1 then
  vim.schedule(setup)
else
  vim.api.nvim_create_autocmd("VimEnter", {
    group = vim.api.nvim_create_augroup("grimoire.surround", { clear = true }),
    once = true,
    callback = function ()
      vim.schedule(setup)
    end,
  })
end
