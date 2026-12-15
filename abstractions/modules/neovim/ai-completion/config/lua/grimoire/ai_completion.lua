local M = {}

local enabled = false
local initialized = false
local upstream_command
local session_subcommands = { "enable", "disable", "toggle" }

function M.enabled()
  return enabled
end

function M.allowed()
  local bufnr = vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.bo[bufnr].buflisted or vim.bo[bufnr].buftype ~= "" then
    return false
  end

  local path = vim.api.nvim_buf_get_name(bufnr)
  local resolved = vim.uv.fs_realpath(path)
  if not resolved then
    return false
  end
  for _, name in ipairs({ vim.fs.basename(path), vim.fs.basename(resolved) }) do
    if name:find("env", 1, true) then
      return false
    end
  end
  return true
end

function M.api_key()
  local key = vim.env.AI_MOP_API_KEY
  if key and vim.trim(key) ~= "" then
    return vim.trim(key)
  end
  local file = vim.env.AI_MOP_API_KEY_FILE
  if file and file ~= "" then
    local ok, lines = pcall(vim.fn.readfile, file)
    if ok then
      key = vim.trim(table.concat(lines, "\n"))
      if key ~= "" then
        return key
      end
    end
  end
end

local function can_request()
  return enabled and M.allowed() and M.api_key() ~= nil
end

local function capture_upstream_command()
  local current = vim.api.nvim_get_commands({}).Minuet
  if current and current.desc == "" then
    upstream_command = current
  end
end

local function install_command()
  vim.api.nvim_create_user_command(
    "Minuet",
    function (args)
      local subcommand = args.fargs[1]
      if vim.tbl_contains(session_subcommands, subcommand) then
        if #args.fargs > 1 then
          vim.notify("Minuet " .. subcommand .. " takes no arguments", vim.log.levels.ERROR)
          return
        end
        M[subcommand]()
        return
      end
      M.setup()
      upstream_command.callback(args)
    end,
    {
      nargs = "+",
      desc = "Control Minuet AI completion",
      complete = function (arglead, cmdline, cursorpos)
        local before = cmdline:sub(1, cursorpos)
        local parts = vim.split(vim.trim(before), "%s+")
        local completed_parts = #parts - (before:match("%s$") and 0 or 1)
        if completed_parts == 1 then
          M.setup()
          local items = vim.tbl_filter(function (item)
            return vim.startswith(item, arglead)
          end, session_subcommands)
          for _, item in ipairs(upstream_command.complete(arglead, cmdline, cursorpos) or {}) do
            if not vim.tbl_contains(items, item) then
              items[#items + 1] = item
            end
          end
          return items
        end
        if vim.tbl_contains(session_subcommands, parts[2]) then
          return {}
        end
        M.setup()
        return upstream_command.complete(arglead, cmdline, cursorpos)
      end,
    }
  )
end

function M.setup()
  if initialized then
    return
  end
  initialized = true
  vim.cmd.packadd("plenary.nvim")
  vim.cmd.packadd("minuet-ai.nvim")
  local transform = {
    function (request)
      if not enabled then
        error("AI completion is disabled")
      end
      if not M.allowed() then
        error("AI completion is not allowed for this buffer")
      end
      return request
    end,
  }
  require("minuet").setup({
    provider = "openai_compatible",
    request_timeout = 10,
    enable_predicates = { can_request },
    virtualtext = { auto_trigger_ft = { "*" } },
    provider_options = {
      openai_compatible = {
        name = "INIAD AI MOP",
        model = "gpt-6.2-sol",
        end_point = "https://api.openai.iniad.org/api/v1/chat/completions",
        api_key = M.api_key,
        transform = transform,
      },
      claude = {
        model = "claude-sonnet-5-5",
        end_point = "https://api.anthropic.iniad.org/api/v1/messages",
        api_key = M.api_key,
        transform = transform,
      },
    },
    duet = { recent_edits = { enabled = false } },
  })
  capture_upstream_command()
  install_command()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].filetype ~= ""
      and vim.b[bufnr].minuet_virtual_text_auto_trigger == nil then
      vim.b[bufnr].minuet_virtual_text_auto_trigger = true
    end
  end
end

function M.enable()
  M.setup()
  enabled = true
  vim.notify("Minuet enabled", vim.log.levels.INFO)
end

function M.disable()
  enabled = false
  local vt = package.loaded["minuet.virtualtext"]
  if vt then
    vt.action.dismiss()
    for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(bufnr) then
        vim.api.nvim_buf_clear_namespace(bufnr, vt.ns_id, 0, -1)
      end
    end
  end
  vim.notify("Minuet disabled", vim.log.levels.INFO)
end

function M.toggle()
  if enabled then
    M.disable()
  else
    M.enable()
  end
end

function M.register()
  capture_upstream_command()
  install_command()

  local function map_cycle(lhs, direction, desc)
    vim.keymap.set("i", lhs, function ()
      if can_request() then
        M.setup()
        require("minuet.virtualtext").action[direction]()
      end
    end, { desc = desc }
    )
  end
  map_cycle("<C-,>", "prev", "Minuet: previous candidate or request completion")
  map_cycle("<C-.>", "next", "Minuet: next candidate or request completion")

  table.insert(require("grimoire.inline_completion").sources, function ()
    local vt = package.loaded["minuet.virtualtext"]
    if enabled and vt and vt.action.is_visible() then
      vt.action.accept()
      return true
    end
    return false
  end)
end

return M
