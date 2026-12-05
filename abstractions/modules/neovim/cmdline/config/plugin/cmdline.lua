vim.o.cmdheight = 0
vim.opt.messagesopt:append("pager:<CR>")

require("vim._core.ui2").enable({
  msg = {
    targets = {
      default = "msg",
      list_cmd = "cmd",
    },
  },
})

local tiny_cmdline = require("tiny-cmdline")
local border = (vim.g.grimoire_cmdline or {}).border

tiny_cmdline.setup({
  width = {
    value = 60,
    min = 1,
    max = 60,
  },
  position = {
    x = "50%",
    y = 3,
  },
  border = border ~= nil and border or "none",
  native_types = {},
  on_reposition = tiny_cmdline.adapters.blink,
})
