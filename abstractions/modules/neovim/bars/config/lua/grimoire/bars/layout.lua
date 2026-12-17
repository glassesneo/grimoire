local c = require("grimoire.bars.components")
local M = {}

local function spaced(component)
  local provider = component.provider
  component.provider = function (self)
    local value = provider(self)
    return value == "" and "" or (value .. " ")
  end
  return component
end

function M.statusline(mode_ends)
  return {
    hl = "StatusLine",
    c.mode(mode_ends.left),
    { provider = " " },
    { flexible = 10, c.path(), c.filename() },
    { provider = " " },
    c.flags(),
    { provider = "%<%=" },
    c.git_diff(),
    c.diagnostics(),
    { provider = "%=" },
    spaced(c.search()),
    spaced(c.lsp()),
    c.filetype(),
    { provider = " " },
    c.mode(mode_ends.right),
  }
end

function M.tabline(buffer_accent)
  local text_lib = require("grimoire.bars.text")
  local accent_glyph = (buffer_accent or "│"):gsub("%%", "%%%%")

  local branch = {
    condition = function ()
      local head = vim.b[vim.api.nvim_get_current_buf()].gitsigns_head
      return head ~= nil and head ~= "" and math.floor(vim.o.columns * 0.2) - 3 > 0
    end,
    init = function (self)
      local raw = vim.fn.strtrans(vim.b[vim.api.nvim_get_current_buf()].gitsigns_head or "")
      local budget = math.floor(vim.o.columns * 0.2) - 3
      self.branch = text_lib.middle(raw, budget):gsub("%%", "%%%%")
    end,
    {
      provider = "󰘬 ",
      hl = function ()
        return { fg = c.hl_get("String").fg or "NONE" }
      end,
    },
    {
      provider = function (self)
        return self.branch .. " "
      end,
      hl = function ()
        return { fg = c.hl_get("TabLine").fg or "NONE" }
      end,
    },
  }

  local slab = {
    hl = function (self)
      local group = self.is_active and "TabLineSel" or "TabLine"
      local hl = c.hl_get(group)
      return { fg = hl.fg or "NONE", bg = hl.bg or "NONE", bold = self.is_active }
    end,
    on_click = {
      callback = function (_, minwid)
        if vim.api.nvim_buf_is_valid(minwid) then
          vim.api.nvim_set_current_buf(minwid)
        end
      end,
      minwid = function (self)
        return self.bufnr
      end,
      name = "grimoire_bars_buffer_click",
    },
    {
      condition = function ()
        return accent_glyph ~= ""
      end,
      provider = accent_glyph,
      hl = function (self)
        local group
        if self.is_active then
          group = "Function"
        elseif self.is_visible then
          group = "TabLine"
        else
          group = "NonText"
        end
        return { fg = c.hl_get(group).fg or "NONE", bold = false }
      end,
    },
    { provider = " " },
    c.file_icon(),
    {
      init = function (self)
        local raw = (self.display_names and self.display_names[self.bufnr]) or "[No Name]"
        local max_width = math.min(32, math.max(12, math.floor(vim.o.columns * 0.3)))
        self.label = text_lib.middle(vim.fn.strtrans(raw), max_width)
      end,
      provider = function (self)
        return self.label:gsub("%%", "%%%%")
      end,
    },
    c.buffer_flags(),
    { provider = " " },
  }

  local buffer = { hl = "TabLineFill", slab, { provider = " " } }

  local left_trunc = { provider = "‹ ", hl = "NonText" }
  local right_trunc = { provider = " ›", hl = "NonText" }
  local buflist = require("heirline.utils").make_buflist(buffer, left_trunc, right_trunc)
  local buflist_init = buflist.init
  buflist.init = function (self)
    buflist_init(self)
    local paths = {}
    for _, bufnr in ipairs(self.buffers or {}) do
      paths[bufnr] = vim.api.nvim_buf_get_name(bufnr)
    end
    self.display_names = text_lib.unique_names(paths)
  end

  return { hl = "TabLineFill", buflist, { provider = "%=" }, branch }
end

return M
