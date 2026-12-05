local config_files = { ".emmyrc.json", ".emmyrc.lua", ".luarc.json", ".luarc.jsonc" }

local function has_workspace_config(path)
  for _, name in ipairs(config_files) do
    if vim.uv.fs_stat(vim.fs.joinpath(path, name)) then
      return true
    end
  end
  return false
end

return {
  on_init = function (client)
    local folder = client.workspace_folders and client.workspace_folders[1]
    if folder and has_workspace_config(folder.name) then
      return
    end
    local library = { vim.env.VIMRUNTIME }
    local lspconfig = vim.api.nvim_get_runtime_file("lua/lspconfig", false)[1]
    if lspconfig then
      table.insert(library, lspconfig)
    end
    client.config.settings = vim.tbl_deep_extend("force", client.config.settings or {}, {
      emmylua = {
        runtime = { version = "LuaJIT" },
        diagnostics = { globals = { "vim" } },
        workspace = { library = library },
      },
    })
    client:notify("workspace/didChangeConfiguration", { settings = client.config.settings })
  end,
}
