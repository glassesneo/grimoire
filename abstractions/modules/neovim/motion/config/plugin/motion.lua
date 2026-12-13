local group = vim.api.nvim_create_augroup("grimoire.motion", { clear = true })

local function setup_jump()
  vim.cmd.packadd("mini.jump")
  require("mini.jump").setup({
    delay = { highlight = 10000000, idle_stop = 2000 },
  })
  vim.cmd.packadd("eyeliner.nvim")
  require("eyeliner").setup({
    highlight_on_key = false,
    default_keymaps = false,
    dim = false,
  })
end

if vim.v.vim_did_enter == 1 then
  vim.schedule(setup_jump)
else
  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    once = true,
    callback = function ()
      vim.schedule(setup_jump)
    end,
  })
end

vim.api.nvim_create_autocmd("CmdlineEnter", {
  group = group,
  once = true,
  callback = function ()
    vim.cmd.packadd("numb.nvim")
    require("numb").setup()
  end,
})

vim.keymap.set("n", "*", function ()
  local word = vim.fn.expand("<cword>")
  if word == "" then
    return
  end
  local pattern = [[\<\V]] .. vim.fn.escape(word, [[\]]) .. [[\m\>]]
  vim.fn.setreg("/", pattern)
  vim.fn.histadd("search", pattern)
  vim.v.searchforward = 1
  vim.v.hlsearch = 1
end, { desc = "Search word without moving" }
)
