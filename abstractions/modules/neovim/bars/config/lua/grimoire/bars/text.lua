local M = {}

local function take(value, budget, from_end)
  local result = ""
  local count = vim.fn.strchars(value, true)
  for offset = 0, count - 1 do
    local index = from_end and (count - offset - 1) or offset
    local char = vim.fn.strcharpart(value, index, 1, true)
    local candidate = from_end and (char .. result) or (result .. char)
    if vim.fn.strdisplaywidth(candidate) > budget then
      break
    end
    result = candidate
  end
  return result
end

function M.middle(value, width)
  if width <= 0 then
    return ""
  end
  if vim.fn.strdisplaywidth(value) <= width then
    return value
  end
  local remaining = width - vim.fn.strdisplaywidth("…")
  local first = take(value, math.ceil(remaining / 2), false)
  local last = take(value, remaining - vim.fn.strdisplaywidth(first), true)
  return first .. "…" .. last
end

local function split_segments(path)
  local normalized = path:gsub("\\", "/")
  local segments = {}
  for part in normalized:gmatch("[^/]+") do
    segments[#segments + 1] = part
  end
  return segments
end

function M.unique_names(paths)
  local names = {}
  local candidates = {}

  for id, path in pairs(paths) do
    if path == "" then
      names[id] = "[No Name]"
    elseif path:match("^%a[%w+.-]*://") then
      local tail = vim.fn.fnamemodify(path, ":t")
      names[id] = tail ~= "" and tail or path
    else
      local segments = split_segments(path)
      if #segments == 0 then
        names[id] = path
      else
        candidates[id] = { segments = segments, depth = 1 }
        names[id] = segments[#segments]
      end
    end
  end

  while true do
    local groups = {}
    for id, _ in pairs(candidates) do
      local label = names[id]
      local group = groups[label]
      if not group then
        group = {}
        groups[label] = group
      end
      group[#group + 1] = id
    end

    local expanded = false
    for _, ids in pairs(groups) do
      if #ids > 1 then
        for _, id in ipairs(ids) do
          local entry = candidates[id]
          if entry.depth < #entry.segments then
            entry.depth = entry.depth + 1
            local start = #entry.segments - entry.depth + 1
            names[id] = table.concat(entry.segments, "/", start, #entry.segments)
            expanded = true
          end
        end
      end
    end

    if not expanded then
      break
    end
  end

  return names
end

return M
