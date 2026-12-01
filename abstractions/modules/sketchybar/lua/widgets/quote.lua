local island = require("lib.island")

local M = {}

function M.read_quotes(path)
    local file = io.open(path, "r")
    if not file then
        return {}
    end
    local quotes = {}
    for line in file:lines() do
        local trimmed = line:match("^%s*(.-)%s*$")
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

function M.setup(sbar, cfg, slot)
    local wcfg = cfg.widgets.quote
    local colors = cfg.colors
    local current_quote = nil
    local reveal_gen = 0
    local schedule_gen = 0

    local transparent_text = colors.textPrimary & 0x00ffffff
    local popup = island.popup(colors, "left")
    local item = sbar.add("item", "quote", {
        position = slot,
        display = wcfg.display,
        drawing = false,
        padding_left = 4,
        padding_right = 8,
        blur_radius = 12,
        icon = {
            string = "\u{f10d}",
            padding_left = 8,
            padding_right = 8
        },
        label = {
            string = "",
            color = transparent_text,
            max_chars = wcfg.max_chars,
            padding_left = 0,
            padding_right = 0,
            scroll_duration = wcfg.scroll_duration
        },
        scroll_texts = false,
        background = island.background(colors),
        popup = popup
    })

    local popup_label = sbar.add("item", "quote.full", {
        position = "popup." .. item.name,
        icon = { drawing = false },
        label = {
            string = "",
            padding_left = 10,
            padding_right = 10
        }
    })

    local hover = island.hover_controller(
        sbar, wcfg.hover_delay,
        function ()
            if current_quote then
                item:set({ popup = { drawing = true } })
            end
        end,
        function ()
            item:set({ popup = { drawing = false } })
        end
    )

    local function collapse()
        item:set({ scroll_texts = false })
        sbar.animate("tanh", 30, function ()
            item:set({
                icon = { padding_right = 8 },
                label = {
                    string = "",
                    padding_left = 0,
                    padding_right = 0,
                    color = transparent_text
                },
                background = { border_color = colors.islandBorder }
            })
        end)
    end

    local function reveal_quote()
        local quotes = M.read_quotes(wcfg.file)
        local next_quote = M.pick_random(quotes, current_quote)
        current_quote = next_quote
        reveal_gen = reveal_gen + 1
        local my_reveal = reveal_gen

        if not next_quote then
            hover.leave()
            item:set({ drawing = false })
            return
        end

        popup_label:set({
            label = { string = next_quote }
        })
        item:set({
            drawing = true,
            scroll_texts = true
        })
        sbar.animate("tanh", 32, function ()
            item:set({
                icon = { padding_right = 6 },
                label = {
                    string = next_quote,
                    padding_left = 4,
                    padding_right = 10,
                    color = colors.textPrimary
                },
                background = { border_color = colors.activeIndicator }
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

    item:subscribe("mouse.clicked", function ()
        reveal_quote()
    end)

    item:subscribe("mouse.entered", function ()
        hover.enter()
    end)

    item:subscribe({ "mouse.exited", "mouse.exited.global", "display_change" }, function ()
        hover.leave()
    end)

    item:subscribe({ "forced", "system_woke" }, function ()
        resync()
    end)

    resync()
end

return M
