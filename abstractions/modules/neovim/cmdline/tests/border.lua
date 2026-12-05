assert(vim.v.errmsg == "", vim.v.errmsg)
assert(vim.o.cmdheight == 0, "expected cmdheight = 0, got " .. tostring(vim.o.cmdheight))

local tiny_cmdline = require("tiny-cmdline")
assert(tiny_cmdline._initialized, "tiny-cmdline was not initialized")
assert(
  not vim.tbl_contains(tiny_cmdline.config.native_types, "/")
    and not vim.tbl_contains(tiny_cmdline.config.native_types, "?"),
  "search prompts should not be excluded from the centered popup"
)

local function open_border(spec)
  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    row = 1,
    col = 1,
    width = 20,
    height = 1,
    border = spec,
  })
  local applied = vim.api.nvim_win_get_config(win).border
  vim.api.nvim_win_close(win, true)
  return applied
end

local expected = vim.o.winborder == "+,-,+,|,+,-,+,|" and { "+", "-", "+", "|", "+", "-", "+", "|" } or vim.o.winborder

assert(
  vim.deep_equal(open_border(tiny_cmdline.config.border), open_border(expected)),
  "tiny-cmdline border did not match neovim.border (" .. vim.o.winborder .. ")"
)

vim.cmd("qa!")
