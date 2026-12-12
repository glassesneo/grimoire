local M = {}

local TICKS_PER_SECOND = 60
local MIN_SCROLL_TICKS = 30

local NO_LINE_START = {
    [0x0021] = true, -- !
    [0x0029] = true, -- )
    [0x002C] = true, -- ,
    [0x002E] = true, -- .
    [0x003A] = true, -- :
    [0x003B] = true, -- ;
    [0x003F] = true, -- ?
    [0x005D] = true, -- ]
    [0x2019] = true, -- ’
    [0x201D] = true, -- ”
    [0x3001] = true, -- 、
    [0x3002] = true, -- 。
    [0x300D] = true, -- 」
    [0x300F] = true, -- 』
    [0x30FB] = true, -- ・
    [0xFF01] = true, -- ！
    [0xFF09] = true, -- ）
    [0xFF0C] = true, -- ，
    [0xFF0E] = true, -- ．
    [0xFF1A] = true, -- ：
    [0xFF1B] = true, -- ；
    [0xFF1F] = true  -- ？
}

local function is_space_cp(cp)
    return cp == 0x0020 or cp == 0x0009 or cp == 0x3000
end

local function is_ascii_word_cp(cp)
    return (cp >= 0x30 and cp <= 0x39) or (cp >= 0x41 and cp <= 0x5A)
        or (cp >= 0x61 and cp <= 0x7A) or cp == 0x27
        or cp == 0x2D
end

function M.trim(text)
    if type(text) ~= "string" then
        return ""
    end
    return (text:match("^%s*(.-)%s*$")) or ""
end

function M.char_width(cp)
    if (cp >= 0x2E80 and cp <= 0x303F) or (cp >= 0x3040 and cp <= 0x4DBF) or (cp >= 0x4E00 and cp <= 0x9FFF)
        or (cp >= 0xAC00 and cp <= 0xD7AF) or (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0xFE10 and cp <= 0xFE6F)
        or (cp >= 0xFF01 and cp <= 0xFF60) or (cp >= 0xFFE0 and cp <= 0xFFE6) or (cp >= 0x1F300 and cp <= 0x1FAFF)
        or (cp >= 0x20000 and cp <= 0x2FA1F) then
        return 2
    end
    return 1
end

function M.display_width(text)
    if type(text) ~= "string" or text == "" then
        return 0
    end
    local total = 0
    for _, cp in utf8.codes(text) do
        total = total + M.char_width(cp)
    end
    return total
end

function M.scroll_layout(text, max_width, cols_per_second)
    local limit = math.max(1, math.floor(max_width or 36))
    local speed = (type(cols_per_second) == "number" and cols_per_second > 0) and cols_per_second or 8.0

    if type(text) ~= "string" or text == "" then
        return {
            max_chars = limit,
            viewport_width = 0,
            total_width = 0,
            needs_scroll = false,
            scroll_duration = math.max(MIN_SCROLL_TICKS, math.floor((limit * TICKS_PER_SECOND / speed) + 0.5))
        }
    end

    local total_width = 0
    local total_chars = 0
    local fit_chars = 0
    local fit_width = 0
    local exceeded = false

    for _, cp in utf8.codes(text) do
        local w = M.char_width(cp)
        total_width = total_width + w
        total_chars = total_chars + 1
        if not exceeded then
            if fit_chars > 0 and (fit_width + w) > limit then
                exceeded = true
            else
                fit_width = fit_width + w
                fit_chars = fit_chars + 1
            end
        end
    end

    local needs_scroll = exceeded
    local max_chars = needs_scroll and math.max(1, fit_chars) or math.max(1, total_chars)
    local viewport_width = needs_scroll and fit_width or total_width
    local scroll_duration = math.max(
        MIN_SCROLL_TICKS, math.floor((math.max(1, viewport_width) * TICKS_PER_SECOND / speed) + 0.5)
    )

    return {
        max_chars = max_chars,
        viewport_width = viewport_width,
        total_width = total_width,
        needs_scroll = needs_scroll,
        scroll_duration = scroll_duration
    }
end

local function tokenize_chars(text)
    local chars = {}
    local positions = {}
    for pos, cp in utf8.codes(text) do
        positions[#positions + 1] = pos
        chars[#chars + 1] = { cp = cp, width = M.char_width(cp) }
    end
    local len = #text
    for i = 1, #chars do
        local start_pos = positions[i]
        local end_pos = (positions[i + 1] or (len + 1)) - 1
        chars[i].str = text:sub(start_pos, end_pos)
    end
    return chars
end

local function join_chars(chars, from_idx, to_idx)
    local parts = {}
    for i = from_idx, to_idx do
        parts[#parts + 1] = chars[i].str
    end
    return M.trim(table.concat(parts))
end

function M.wrap_lines(text, max_width)
    local cleaned = M.trim(text)
    if cleaned == "" then
        return {}
    end
    local limit = math.max(1, math.floor(max_width or 48))
    local chars = tokenize_chars(cleaned)
    local total_chars = #chars
    local lines = {}
    local start_idx = 1

    while start_idx <= total_chars do
        while start_idx <= total_chars and is_space_cp(chars[start_idx].cp) do
            start_idx = start_idx + 1
        end
        if start_idx > total_chars then
            break
        end

        local acc_w = 0
        local cut_idx = start_idx
        for i = start_idx, total_chars do
            local next_w = acc_w + chars[i].width
            if i > start_idx and next_w > limit then
                break
            end
            acc_w = next_w
            cut_idx = i
        end

        if cut_idx < total_chars then
            local next_cp = chars[cut_idx + 1].cp
            local breaks_ascii_word = is_ascii_word_cp(chars[cut_idx].cp)
                and (is_ascii_word_cp(next_cp) or NO_LINE_START[next_cp])
            if breaks_ascii_word then
                local space_cut = nil
                for i = cut_idx, start_idx + 1, -1 do
                    if is_space_cp(chars[i].cp) then
                        space_cut = i - 1
                        break
                    end
                end
                if space_cut and space_cut >= start_idx then
                    cut_idx = space_cut
                end
            elseif NO_LINE_START[next_cp] and cut_idx > start_idx and not NO_LINE_START[chars[cut_idx].cp] then
                cut_idx = cut_idx - 1
            end
        end

        local line = join_chars(chars, start_idx, cut_idx)
        if line ~= "" then
            lines[#lines + 1] = line
        end
        start_idx = cut_idx + 1
    end

    return lines
end

return M
