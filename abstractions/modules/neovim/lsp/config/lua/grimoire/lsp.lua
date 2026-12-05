local M = {}

function M.setup(spec)
  local server_fts = {}
  local formatters = {}

  for _, entry in pairs(spec.registrations) do
    for _, ft in ipairs(entry.filetypes) do
      formatters[ft] = formatters[ft] or {}
      for server, opts in pairs(entry.servers) do
        server_fts[server] = server_fts[server] or {}
        server_fts[server][ft] = true
        if opts.format then
          formatters[ft][server] = true
        end
      end
    end
  end

  local servers = vim.tbl_keys(server_fts)
  table.sort(servers)
  for _, server in ipairs(servers) do
    local fts = vim.tbl_keys(server_fts[server])
    table.sort(fts)
    vim.lsp.config(server, { filetypes = fts })
  end
  if #servers > 0 then
    vim.lsp.enable(servers)
  end

  local group = vim.api.nvim_create_augroup("grimoire.lsp", { clear = true })
  if spec.format then
    vim.api.nvim_create_autocmd("BufWritePre", {
      group = group,
      callback = function (args)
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
