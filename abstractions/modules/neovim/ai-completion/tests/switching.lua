local root = vim.fn.tempname()
vim.fn.mkdir(root, "p")

local main = root .. "/main.lua"
vim.fn.writefile({ "local value = 123" }, main)
vim.cmd("edit " .. vim.fn.fnameescape(main))
vim.api.nvim_win_set_cursor(0, { 1, 17 })
vim.env.AI_MOP_API_KEY = "synthetic-key"
vim.env.AI_MOP_API_KEY_FILE = nil

local requests = {}
vim.system = function (command)
  local endpoint = command[#command]
  for _, arg in ipairs(command) do
    if arg:sub(1, 1) == "@" then
      vim.fn.delete(arg:sub(2))
    end
  end
  requests[#requests + 1] = endpoint
  return { pid = #requests, kill = function () end }
end

local top = vim.fn.getcompletion("Minuet ", "cmdline")
for _, item in ipairs({ "enable", "disable", "toggle", "change_provider" }) do
  assert(vim.tbl_contains(top, item), "missing :Minuet completion: " .. item)
end
assert(vim.deep_equal(vim.fn.getcompletion("Minuet toggle ", "cmdline"), {}), "toggle takes no arguments")
local providers = vim.fn.getcompletion("Minuet change_provider ", "cmdline")
assert(vim.tbl_contains(providers, "claude"), "upstream subcommand completion must remain available")

vim.cmd("Minuet change_provider claude")

local minuet = require("minuet")
if minuet.config then
  minuet.config.debounce = 0
  minuet.config.throttle = 0
end

local real_mode = vim.fn.mode
local function auto_trigger()
  if minuet.config then
    minuet.config.debounce = 0
    minuet.config.throttle = 0
  end
  vim.fn.mode = function ()
    return "i"
  end
  vim.api.nvim_exec_autocmds("InsertEnter", {})
  vim.wait(30)
  vim.fn.mode = real_mode
end

local previous = vim.fn.maparg("<C-,>", "i", false, true).callback
local next_candidate = vim.fn.maparg("<C-.>", "i", false, true).callback

auto_trigger()
assert(#requests == 0, "automatic completion must not fire before :Minuet enable")

vim.fn.mode = function ()
  return "i"
end
previous()
next_candidate()
vim.fn.mode = real_mode
assert(#requests == 0, "manual keys must not fire before :Minuet enable")

if package.loaded["minuet.backends.claude"] or minuet.config then
  pcall(require("minuet.backends.claude").complete, {
    lines_before = "local value = 123",
    lines_after = "",
    opts = { is_incomplete_before = false, is_incomplete_after = false },
  }, function () end
  )
  assert(#requests == 0, "backend requests must be blocked while disabled")
end

vim.cmd("Minuet enable")
auto_trigger()
assert(#requests == 1, "automatic completion must fire on an already-open buffer once enabled")
assert(
  requests[1] == "https://api.anthropic.iniad.org/api/v1/messages", "provider chosen while disabled must be preserved"
)

local second = root .. "/second.lua"
vim.fn.writefile({ "local other = 456" }, second)
vim.cmd("edit " .. vim.fn.fnameescape(second))
vim.api.nvim_win_set_cursor(0, { 1, 17 })
auto_trigger()
assert(#requests == 2, ":Minuet enable must apply across buffers in the session")

local vt = require("minuet.virtualtext")
vim.api.nvim_buf_set_extmark(0, vt.ns_id, 0, 0, {
  id = 1,
  virt_text = { { "ghost", "MinuetVirtualText" } },
  virt_text_pos = "inline",
})
assert(vt.action.is_visible(), "fixture must display virtualtext before disabling")

vim.cmd("Minuet disable")
assert(not vt.action.is_visible(), ":Minuet disable must dismiss visible virtualtext")
auto_trigger()
vim.fn.mode = function ()
  return "i"
end
previous()
next_candidate()
vim.fn.mode = real_mode
assert(#requests == 2, "automatic and manual requests must stop after :Minuet disable")

vim.cmd("Minuet toggle")
vim.fn.mode = function ()
  return "i"
end
next_candidate()
vim.fn.mode = real_mode
assert(#requests == 3, ":Minuet toggle must re-enable requests")

vim.cmd("Minuet toggle")
vim.fn.mode = function ()
  return "i"
end
next_candidate()
vim.fn.mode = real_mode
assert(#requests == 3, ":Minuet toggle must disable requests when enabled")

vim.fn.delete(root, "rf")
print("Minuet session-wide default-off and runtime switching verified")
vim.cmd("qa!")
