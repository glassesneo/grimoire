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

require("img-clip").setup({
  default = {
    copy_images = true,
    drag_and_drop = {
      enabled = true,
      insert_mode = true,
    },
  },
})
