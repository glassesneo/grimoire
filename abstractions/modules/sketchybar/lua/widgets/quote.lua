local island = require("lib.island")

local M = {}

local MAX_POPUP_LINES = 8
local COLLAPSE_HIDE_DELAY = 0.42
local HOVER_LEAVE_GRACE = 0.08
local BAR_WIDTH = 4
local BAR_HITBOX_WIDTH = 16
local BAR_IDLE_HEIGHT = 8
local BAR_HOVER_HEIGHT = 12
local BAR_ACTIVE_HEIGHT = 18
local POPUP_LINE_HEIGHT = 22
local POPUP_EDGE_HEIGHT = 28
local POPUP_SINGLE_HEIGHT = 34
local POPUP_EDGE_OFFSET = 3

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

local function with_alpha(color, alpha_byte)
    return (color & 0x00ffffff) | ((alpha_byte & 0xff) << 24)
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

local function trim_text(text)
    if type(text) ~= "string" then
        return ""
    end
    return (text:match("^%s*(.-)%s*$")) or ""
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
    return trim_text(table.concat(parts))
end

function M.wrap_lines(text, max_width)
    local cleaned = trim_text(text)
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

function M.needs_scroll(text, max_chars)
    if type(text) ~= "string" or not max_chars or max_chars <= 0 then
        return false
    end
    local len = utf8.len(text) or #text
    return len > max_chars
end

function M.should_show_popup(text, max_chars, expanded)
    if type(text) ~= "string" or text == "" then
        return false
    end
    if not expanded then
        return true
    end
    return M.needs_scroll(text, max_chars)
end

function M.pick_accent(accents, text, previous_accent)
    if type(accents) ~= "table" or #accents == 0 then
        return previous_accent
    end
    if #accents == 1 then
        return accents[1]
    end
    local hash = 0
    if type(text) == "string" then
        for i = 1, #text do
            hash = (hash * 31 + text:byte(i)) % 2147483647
        end
    end
    local idx = (hash % #accents) + 1
    if accents[idx] == previous_accent then
        idx = (idx % #accents) + 1
    end
    return accents[idx]
end

function M.item_order_for_slot(slot)
    if slot == "q" or slot == "right" then
        return { "body", "bar" }
    end
    return { "bar", "body" }
end

function M.popup_align_for_slot(slot, expanded)
    if slot == "q" or slot == "right" then
        return expanded and "left" or "right"
    end
    if slot == "center" then
        return "center"
    end
    return "left"
end

function M.read_quotes(path)
    local file = io.open(path, "r")
    if not file then
        return {}
    end
    local quotes = {}
    for line in file:lines() do
        local trimmed = trim_text(line)
        if trimmed ~= "" and not trimmed:match("^#") then
            quotes[#quotes + 1] = trimmed
        end
    end
    file:close()
    return quotes
end

function M.pick_random(quotes, previous, rand_fn)
    local n = #quotes
    if n == 0 then
        return nil
    end
    if n == 1 then
        return quotes[1]
    end
    local rng = rand_fn or math.random
    local candidates = {}
    for i = 1, n do
        if quotes[i] ~= previous then
            candidates[#candidates + 1] = quotes[i]
        end
    end
    if #candidates == 0 then
        return quotes[1]
    end
    return candidates[rng(#candidates)]
end

function M.delay_to_next_interval(min, sec, interval_minutes)
    local interval_sec = interval_minutes * 60
    local elapsed = (min * 60 + sec) % interval_sec
    local remaining = (interval_sec - elapsed) + 0.05
    if remaining < 0.1 then
        return 0.1
    end
    return remaining
end

local function pack_popup_lines(text, popup_width)
    local lines = M.wrap_lines(text, popup_width)
    if #lines <= MAX_POPUP_LINES then
        return lines
    end
    local packed = {}
    for i = 1, MAX_POPUP_LINES - 1 do
        packed[i] = lines[i]
    end
    local overflow = {}
    for i = MAX_POPUP_LINES, #lines do
        overflow[#overflow + 1] = lines[i]
    end
    packed[MAX_POPUP_LINES] = table.concat(overflow, " ")
    return packed
end

function M.setup(sbar, cfg, slot)
    local wcfg = cfg.widgets.quote
    local colors = cfg.colors
    local accents = colors.quoteAccents or { colors.accent }
    local current_quote = nil
    local current_accent = accents[1] or colors.accent
    local expanded = false
    local is_hovered = false
    local reveal_gen = 0
    local schedule_gen = 0
    local leave_gen = 0

    local transparent_text = with_alpha(colors.textPrimary, 0x00)
    local popup_surface = with_alpha(colors.quoteSurface, 0xf2)
    local popup_cfg = {
        drawing = false,
        align = M.popup_align_for_slot(slot, false),
        height = POPUP_LINE_HEIGHT,
        y_offset = 8,
        blur_radius = 12,
        background = {
            drawing = true,
            color = popup_surface,
            corner_radius = 8,
            border_width = 2,
            border_color = with_alpha(current_accent, 0xcc)
        }
    }

    local item_specs = {
        bar = {
            name = "quote.bar",
            props = {
                position = slot,
                display = wcfg.display,
                drawing = false,
                width = BAR_HITBOX_WIDTH,
                align = "center",
                padding_left = 4,
                padding_right = 0,
                icon = {
                    drawing = true,
                    string = "",
                    width = BAR_WIDTH,
                    padding_left = 0,
                    padding_right = 0,
                    background = {
                        drawing = true,
                        color = colors.quoteIdle,
                        height = BAR_IDLE_HEIGHT,
                        corner_radius = 2
                    }
                },
                label = { drawing = false },
                popup = popup_cfg
            }
        },
        body = {
            name = "quote.body",
            props = {
                position = slot,
                display = wcfg.display,
                drawing = false,
                padding_left = 0,
                padding_right = 0,
                icon = { drawing = false },
                label = {
                    string = "",
                    font = {
                        family = cfg.fonts.label,
                        style = "Bold Italic",
                        size = 14.5
                    },
                    color = transparent_text,
                    max_chars = wcfg.max_chars,
                    scroll_duration = wcfg.scroll_duration,
                    padding_left = 2,
                    padding_right = 12
                },
                scroll_texts = false
            }
        }
    }

    local items = {}
    for _, key in ipairs(M.item_order_for_slot(slot)) do
        local spec = item_specs[key]
        items[key] = sbar.add("item", spec.name, spec.props)
    end

    local bar = items.bar
    local body = items.body

    local island_bracket = sbar.add(
        "bracket", "quote.island",
        {
            bar.name,
            body.name
        },
        {
            background = {
                drawing = false,
                color = 0x00000000,
                corner_radius = 5,
                height = 26,
                border_width = 0,
                border_color = 0x00000000
            }
        }
    )

    local popup_lines = {}
    for i = 1, MAX_POPUP_LINES do
        popup_lines[i] = sbar.add("item", "quote.popup." .. tostring(i), {
            position = "popup." .. bar.name,
            drawing = false,
            icon = { drawing = false },
            background = {
                drawing = false,
                color = 0x00000000,
                height = 0
            },
            label = {
                string = "",
                font = {
                    family = cfg.fonts.label,
                    style = "Regular",
                    size = 14.0
                },
                color = colors.textPrimary,
                y_offset = 0,
                padding_left = 16,
                padding_right = 16
            }
        })
    end

    local function update_popup(text)
        local lines = pack_popup_lines(text, wcfg.popup_width)
        local count = #lines
        for i = 1, MAX_POPUP_LINES do
            if lines[i] then
                local bg_drawing = false
                local bg_height = 0
                local y_offset = 0
                if count == 1 then
                    bg_drawing = true
                    bg_height = POPUP_SINGLE_HEIGHT
                elseif i == 1 then
                    bg_drawing = true
                    bg_height = POPUP_EDGE_HEIGHT
                    y_offset = -POPUP_EDGE_OFFSET
                elseif i == count then
                    bg_drawing = true
                    bg_height = POPUP_EDGE_HEIGHT
                    y_offset = POPUP_EDGE_OFFSET
                end
                popup_lines[i]:set({
                    drawing = true,
                    background = {
                        drawing = bg_drawing,
                        height = bg_height
                    },
                    label = {
                        string = lines[i],
                        y_offset = y_offset
                    }
                })
            else
                popup_lines[i]:set({
                    drawing = false,
                    background = {
                        drawing = false,
                        height = 0
                    },
                    label = {
                        string = "",
                        y_offset = 0
                    }
                })
            end
        end
    end

    local hover = island.hover_controller(
        sbar, wcfg.hover_delay,
        function ()
            if M.should_show_popup(current_quote, wcfg.max_chars, expanded) then
                bar:set({
                    popup = {
                        align = M.popup_align_for_slot(slot, expanded),
                        background = {
                            border_color = with_alpha(current_accent, 0xcc)
                        },
                        drawing = true
                    }
                })
            end
        end,
        function ()
            bar:set({ popup = { drawing = false } })
        end
    )

    local function on_hover_enter()
        leave_gen = leave_gen + 1
        is_hovered = true
        if not expanded and current_quote then
            sbar.animate("tanh", 10, function ()
                bar:set({
                    icon = {
                        background = {
                            color = current_accent,
                            height = BAR_HOVER_HEIGHT
                        }
                    }
                })
            end)
        end
        hover.enter()
    end

    local function on_hover_leave_immediate()
        leave_gen = leave_gen + 1
        is_hovered = false
        if not expanded and current_quote then
            sbar.animate("tanh", 12, function ()
                bar:set({
                    icon = {
                        background = {
                            color = colors.quoteIdle,
                            height = BAR_IDLE_HEIGHT
                        }
                    }
                })
            end)
        end
        hover.leave()
    end

    local function on_hover_leave_item()
        leave_gen = leave_gen + 1
        local my_leave = leave_gen
        sbar.delay(HOVER_LEAVE_GRACE, function ()
            if leave_gen == my_leave then
                on_hover_leave_immediate()
            end
        end)
    end

    local function hide_all()
        expanded = false
        on_hover_leave_immediate()
        bar:set({ drawing = false })
        body:set({ drawing = false, scroll_texts = false, label = { string = "" } })
        island_bracket:set({ background = { drawing = false } })
    end

    local function collapse()
        reveal_gen = reveal_gen + 1
        local my_collapse = reveal_gen
        expanded = false
        body:set({ scroll_texts = false })
        bar:set({
            popup = {
                align = M.popup_align_for_slot(slot, false),
                drawing = false
            }
        })

        sbar.animate("tanh", 24, function ()
            body:set({ label = { color = transparent_text } })
            bar:set({
                icon = {
                    background = {
                        color = colors.quoteIdle,
                        height = BAR_IDLE_HEIGHT
                    }
                }
            })
            island_bracket:set({
                background = { color = 0x00000000 }
            })
        end)

        sbar.delay(COLLAPSE_HIDE_DELAY, function ()
            if reveal_gen == my_collapse then
                body:set({ drawing = false, label = { string = "" } })
                island_bracket:set({ background = { drawing = false } })
            end
        end)
    end

    local function reveal_quote()
        local quotes = M.read_quotes(wcfg.file)
        local next_quote = M.pick_random(quotes, current_quote)
        current_quote = next_quote
        reveal_gen = reveal_gen + 1
        local my_reveal = reveal_gen

        if not next_quote then
            hide_all()
            return
        end

        current_accent = M.pick_accent(accents, next_quote, current_accent) or colors.accent
        expanded = true
        update_popup(next_quote)

        local wants_popup = M.should_show_popup(next_quote, wcfg.max_chars, true)
        local popup_patch = {
            align = M.popup_align_for_slot(slot, true),
            background = {
                border_color = with_alpha(current_accent, 0xcc)
            }
        }
        if not wants_popup then
            popup_patch.drawing = false
        end

        bar:set({
            drawing = true,
            popup = popup_patch
        })
        if not wants_popup then
            hover.leave()
        elseif is_hovered then
            hover.enter()
        end
        body:set({
            drawing = true,
            scroll_texts = true,
            label = {
                string = next_quote,
                color = transparent_text
            }
        })
        island_bracket:set({
            background = { drawing = true }
        })

        sbar.animate("tanh", 26, function ()
            bar:set({
                icon = {
                    background = {
                        color = current_accent,
                        height = BAR_ACTIVE_HEIGHT
                    }
                }
            })
            body:set({
                label = { color = colors.textPrimary }
            })
            island_bracket:set({
                background = { color = colors.quoteSurface }
            })
        end)

        sbar.delay(wcfg.display_seconds, function ()
            if reveal_gen == my_reveal then
                collapse()
            end
        end)
    end

    local function schedule_next(gen)
        if gen ~= schedule_gen then
            return
        end
        local min = tonumber(os.date("%M")) or 0
        local sec = tonumber(os.date("%S")) or 0
        local delay = M.delay_to_next_interval(min, sec, wcfg.interval_minutes)
        sbar.delay(delay, function ()
            if gen ~= schedule_gen then
                return
            end
            reveal_quote()
            schedule_next(gen)
        end)
    end

    local function resync()
        schedule_gen = schedule_gen + 1
        reveal_quote()
        schedule_next(schedule_gen)
    end

    bar:subscribe("mouse.clicked", reveal_quote)
    body:subscribe("mouse.clicked", reveal_quote)

    for _, target in ipairs({ bar, body }) do
        target:subscribe("mouse.entered", on_hover_enter)
        target:subscribe("mouse.exited", on_hover_leave_item)
        target:subscribe({ "mouse.exited.global", "display_change" }, on_hover_leave_immediate)
    end

    bar:subscribe({ "forced", "system_woke" }, resync)

    resync()
end

return M
