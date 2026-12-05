vim.cmd("edit example.cr")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'puts "hi"' })
assert(vim.bo.filetype == "crystal", "expected crystal filetype, got " .. vim.bo.filetype)
assert(vim.treesitter.query.get("crystal", "highlights") ~= nil, "crystal highlights query loaded")
assert(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil, "treesitter highlighter active")
local lsp_cfg = vim.lsp.config["crystalline"]
assert(lsp_cfg ~= nil and vim.deep_equal(lsp_cfg.cmd, { "crystalline" }), "crystalline config resolved")
assert(vim.v.errmsg == "", "unexpected Neovim error: " .. vim.v.errmsg)

vim.cmd("qa!")
