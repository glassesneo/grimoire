local rex = vim.env.ZELLIJ == nil and vim.env.REX_BIN_DIR ~= nil and vim.env.REX_BIN_DIR .. "/rex" or nil
local zellij_loaded = false

local function load_zellij_nav()
  if zellij_loaded then
    return
  end
  zellij_loaded = true
  vim.cmd.packadd("zellij-nav.nvim")
  require("zellij-nav").setup()
end

for key, direction in pairs({ h = "Left", j = "Down", k = "Up", l = "Right" }) do
  local navigate
  if rex ~= nil then
    navigate = function ()
      local window = vim.fn.winnr()
      vim.cmd.wincmd(key)
      if vim.fn.winnr() == window then
        vim.system({ rex, "focus", direction:lower() })
      end
    end
  else
    navigate = function ()
      load_zellij_nav()
      vim.cmd("ZellijNavigate" .. direction)
    end
  end
  vim.keymap.set("n", "<M-" .. key .. ">", navigate, {
    silent = true,
    desc = "Navigate " .. direction:lower(),
  })
end
