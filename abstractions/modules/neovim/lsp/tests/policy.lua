local formatted = {}
local notifications = {}
local attached = {}

assert(
  vim.deep_equal(vim.lsp.config["shared_ls"].filetypes, { "ft_a", "ft_b" }),
  "shared server receives only the union of registered filetypes"
)
assert(
  vim.deep_equal(vim.lsp.config["checker_ls"].filetypes, { "ft_multi" }),
  "single-owner server receives registered filetypes"
)
assert(vim.lsp.is_enabled("shared_ls"), "shared_ls enabled")
assert(vim.lsp.is_enabled("checker_ls"), "checker_ls enabled")
assert(vim.lsp.is_enabled("fmt_ls"), "fmt_ls enabled")

vim.lsp.enable({ "shared_ls", "checker_ls", "fmt_ls" }, false)

vim.notify = function (msg)
  table.insert(notifications, msg)
end

vim.lsp.get_clients = function (opts)
  return attached[opts.bufnr] or {}
end

vim.lsp.buf.format = function (opts)
  local matched = vim.tbl_filter(opts.filter, attached[opts.bufnr] or {})
  local names = {}
  for _, client in ipairs(matched) do
    table.insert(names, client.name)
  end
  table.sort(names)
  table.insert(formatted, { bufnr = opts.bufnr, servers = names })
end

local multi_buf = vim.api.nvim_create_buf(true, false)
vim.bo[multi_buf].filetype = "ft_multi"
attached[multi_buf] = { { name = "checker_ls" } }
vim.api.nvim_exec_autocmds("BufWritePre", { buffer = multi_buf })
assert(#formatted == 0, "non-formatting server does not format")
assert(#notifications == 0, "no notification when formatting server is absent")

attached[multi_buf] = { { name = "checker_ls" }, { name = "fmt_ls" } }
vim.api.nvim_exec_autocmds("BufWritePre", { buffer = multi_buf })
assert(#formatted == 1, "formatting runs when allowed server is attached")
assert(
  vim.deep_equal(formatted[1], { bufnr = multi_buf, servers = { "fmt_ls" } }), "only formatting server is selected"
)

local shared_buf = vim.api.nvim_create_buf(true, false)
attached[shared_buf] = { { name = "shared_ls" } }
vim.bo[shared_buf].filetype = "ft_a"
vim.api.nvim_exec_autocmds("BufWritePre", { buffer = shared_buf })
assert(#formatted == 2, "shared server formats filetype with format = true")
assert(vim.deep_equal(formatted[2], { bufnr = shared_buf, servers = { "shared_ls" } }), "shared_ls selected for ft_a")

vim.bo[shared_buf].filetype = "ft_b"
vim.api.nvim_exec_autocmds("BufWritePre", { buffer = shared_buf })
assert(#formatted == 2, "shared server does not format filetype with format = false")
assert(#notifications == 0, "staying silent when format is disabled for filetype")
assert(vim.v.errmsg == "", "unexpected Neovim error: " .. vim.v.errmsg)

vim.cmd("qa!")
