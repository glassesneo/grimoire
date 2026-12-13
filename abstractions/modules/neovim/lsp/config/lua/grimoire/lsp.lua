local M = {}

function M.setup(spec)
  local server_fts = {}
  local ft_servers = {}
  local formatters = {}

  for _, entry in pairs(spec.registrations) do
    for _, ft in ipairs(entry.filetypes) do
      formatters[ft] = formatters[ft] or {}
      ft_servers[ft] = ft_servers[ft] or {}
      for server, opts in pairs(entry.servers) do
        server_fts[server] = server_fts[server] or {}
        server_fts[server][ft] = true
        ft_servers[ft][server] = true
        if opts.format then
          formatters[ft][server] = true
        end
      end
    end
  end

  local pack_loaded = false
  local enabled_servers = {}

  local function activate(ft)
    local servers_map = ft_servers[ft]
    if not servers_map then
      return
    end
    local pending = {}
    for server in pairs(servers_map) do
      if not enabled_servers[server] then
        pending[#pending + 1] = server
      end
    end
    if #pending == 0 then
      return
    end
    if not pack_loaded then
      pack_loaded = true
      vim.cmd.packadd("nvim-lspconfig")
    end
    table.sort(pending)
    for _, server in ipairs(pending) do
      local fts = vim.tbl_keys(server_fts[server])
      table.sort(fts)
      vim.lsp.config(server, { filetypes = fts })
      enabled_servers[server] = true
    end
    vim.lsp.enable(pending)
  end

  local group = vim.api.nvim_create_augroup("grimoire.lsp", { clear = true })
  local all_fts = vim.tbl_keys(ft_servers)
  if #all_fts > 0 then
    table.sort(all_fts)
    vim.api.nvim_create_autocmd("FileType", {
      group = group,
      pattern = all_fts,
      callback = function (args)
        activate(vim.bo[args.buf].filetype)
      end,
    })
  end

  if spec.format then
    vim.api.nvim_create_autocmd("BufWritePre", {
      group = group,
      callback = function (args)
        if not package.loaded["vim.lsp"] then
          return
        end
        local allowed = formatters[vim.bo[args.buf].filetype]
        if not allowed then
          return
        end
        local filter = function (client)
          return allowed[client.name] == true
        end
        local clients = vim.tbl_filter(
          filter, vim.lsp.get_clients({ bufnr = args.buf, method = "textDocument/formatting" })
        )
        if #clients > 0 then
          vim.lsp.buf.format({
            bufnr = args.buf,
            timeout_ms = 500,
            filter = filter,
          })
        end
      end,
    })
  end
end

return M
