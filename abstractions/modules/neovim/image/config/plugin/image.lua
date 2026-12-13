if vim.env.TERM_PROGRAM == "rex" or vim.env.REX_SERVER ~= nil then
  local ok, terminal = pcall(require, "snacks.image.terminal")
  if ok then
    local envs = terminal.envs()
    local has_rex = false
    for _, env in ipairs(envs) do
      if env.name == "rex" then
        has_rex = true
        break
      end
    end
    if not has_rex then
      table.insert(envs, 1, {
        name = "rex",
        terminal = "rex",
        env = { TERM_PROGRAM = "rex", REX_SERVER = true },
        supported = true,
        placeholders = true,
      })
    end
  end
end

local img_clip_loaded = false
local original_paste = vim.paste
local img_clip_commands = { "PasteImage", "ImgClipDebug", "ImgClipConfig" }

local function load_img_clip()
  if img_clip_loaded then
    return
  end
  img_clip_loaded = true
  vim.paste = original_paste
  for _, command in ipairs(img_clip_commands) do
    pcall(vim.api.nvim_del_user_command, command)
  end
  vim.cmd.packadd("img-clip.nvim")
  require("img-clip").setup({
    default = {
      copy_images = true,
      drag_and_drop = {
        enabled = true,
        insert_mode = true,
      },
    },
  })
end

for _, command in ipairs(img_clip_commands) do
  vim.api.nvim_create_user_command(command, function ()
    load_img_clip()
    vim.cmd(command)
  end, {}
  )
end

vim.paste = function (lines, phase)
  load_img_clip()
  return vim.paste(lines, phase)
end
