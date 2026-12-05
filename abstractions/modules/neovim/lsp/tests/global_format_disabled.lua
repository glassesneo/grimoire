vim.lsp.enable("fmt_ls", false)

local called = false
vim.lsp.get_clients = function ()
  return { { name = "fmt_ls" } }
end
vim.lsp.buf.format = function ()
  called = true
end

local buf = vim.api.nvim_create_buf(true, false)
vim.bo[buf].filetype = "ft_a"
vim.api.nvim_exec_autocmds("BufWritePre", { buffer = buf })
assert(not called, "format called despite neovim.lsp.format = false")
assert(vim.v.errmsg == "", "unexpected Neovim error: " .. vim.v.errmsg)

vim.cmd("qa!")
