vim.cmd("edit example.mbt")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "fn main {", '  println("hi")', "}" })
assert(vim.bo.filetype == "moonbit", "expected moonbit filetype, got " .. vim.bo.filetype)
assert(vim.treesitter.query.get("moonbit", "highlights") ~= nil, "moonbit highlights query loaded")
assert(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil, "treesitter highlighter active")
assert(vim.bo.indentexpr == "v:lua.require'nvim-treesitter'.indentexpr()", "treesitter indentexpr set")
local lsp_cfg = vim.lsp.config["moonbit_lsp"]
assert(lsp_cfg ~= nil and vim.deep_equal(lsp_cfg.cmd, { "moonbit-lsp" }), "moonbit_lsp config resolved")

vim.cmd("qa!")
