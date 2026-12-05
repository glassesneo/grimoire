local cfg = assert(vim.lsp.config["emmylua_ls"], "emmylua_ls resolved")
local notified = 0
local plain_client = {
  workspace_folders = { { name = vim.env.PLAIN } },
  config = { settings = vim.deepcopy(cfg.settings or {}) },
  notify = function ()
    notified = notified + 1
  end,
}
cfg.on_init(plain_client)
local lib_paths = (((plain_client.config.settings or {}).emmylua or {}).workspace or {}).library or {}
assert(vim.tbl_contains(lib_paths, vim.env.VIMRUNTIME), "plain workspace receives VIMRUNTIME")
assert(notified == 1, "plain workspace notifies updated settings")

local configured_client = {
  workspace_folders = { { name = vim.env.CONFIGURED } },
  config = { settings = vim.deepcopy(cfg.settings or {}) },
  notify = function ()
    error("configured workspace must not override settings")
  end,
}
cfg.on_init(configured_client)
assert(
  (((configured_client.config.settings or {}).emmylua or {}).workspace) == nil,
  "configured workspace keeps its own config"
)

vim.cmd("qa!")
