assert(vim.v.errmsg == "", vim.v.errmsg)

local Config = require("noice.config")
local Message = require("noice.message")
local View = require("noice.view")

require("noice").setup = Config.setup
vim.api.nvim_exec_autocmds("CmdlineEnter", {})

local function render(view_name, title)
  local view = View.get_view(view_name)
  if title then
    local message = Message("cmdline")
    message:set("value")
    message.title = title
    view._messages = { message }
  end
  view:show()
  local lines = view._nui.border and view._nui.border.bufnr
    and vim.api.nvim_buf_get_lines(view._nui.border.bufnr, 0, -1, false)
    or {}
  view:hide()
  return lines
end

local input_view = ((Config.options.cmdline.format.input and Config.options.cmdline.format.input.view)
  or "cmdline_input")

if vim.o.winborder == "+,-,+,|,+,-,+,|" then
  local popup = render("cmdline_popup")
  assert(popup[1]:match("^%+%-+%+$") ~= nil, "custom border top edge was not applied to cmdline_popup")
  assert(popup[2]:match("^| +|$") ~= nil, "custom border side edges were not applied to cmdline_popup")
  assert(popup[3]:match("^%+%-+%+$") ~= nil, "custom border bottom edge was not applied to cmdline_popup")

  local input_lines = render(input_view, " Prompt ")
  assert(input_lines[1]:match("^%+%-+%+$") ~= nil, "cmdline input kept a different border from cmdline_popup")
else
  assert(vim.deep_equal(render("cmdline_popup"), { "" }), "borderless or shadow popup rendered border glyphs")
  assert(
    vim.deep_equal(render(input_view, " Prompt "), { "" }),
    "borderless or shadow cmdline input failed or rendered border glyphs on prompt titles"
  )
end

vim.cmd("qa!")
