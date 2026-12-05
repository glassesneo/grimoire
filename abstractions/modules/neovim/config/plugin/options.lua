vim.o.number = true
vim.o.cursorcolumn = true
vim.o.list = true
vim.o.signcolumn = "yes"

vim.o.tabstop = 2
vim.o.shiftwidth = 2
vim.o.expandtab = true

vim.o.ignorecase = true
vim.o.smartcase = true

vim.o.timeoutlen = 300

vim.o.clipboard = "unnamedplus"
vim.o.undofile = true

-- In Rex, send yanks to the connected client via OSC 52 rather than the server's local pbcopy,
-- while keeping paste backed by the unnamed register so `p` never blocks on OSC 52 queries.
if vim.env.TERM_PROGRAM == "rex" or vim.env.REX_SERVER ~= nil then
  local osc52 = require("vim.ui.clipboard.osc52")
  local function paste()
    return { vim.fn.split(vim.fn.getreg(""), "\n", true), vim.fn.getregtype("") }
  end
  vim.g.clipboard = {
    name = "rex-osc52",
    copy = {
      ["+"] = osc52.copy("+"),
      ["*"] = osc52.copy("*"),
    },
    paste = {
      ["+"] = paste,
      ["*"] = paste,
    },
  }
end
