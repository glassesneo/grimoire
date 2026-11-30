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

function M.setup(sbar, cfg, slot)
    local wcfg = cfg.widgets.quote
    local colors = cfg.colors
    local current_quote = nil

    local popup = island.popup(colors, "left")
    local item = sbar.add("item", "quote", {
        position = slot,
        display = wcfg.display,
        drawing = false,
        padding_left = 4,
        padding_right = 8,
        blur_radius = 12,
        icon = {
            string = "\u{1002FF}",
            padding_left = 8,
            padding_right = 6
        },
        label = {
            string = "",
            max_chars = wcfg.max_chars,
            padding_right = 10,
            scroll_duration = 180
        },
        scroll_texts = true,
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

    local function reload_quote()
        local quotes = M.read_quotes(wcfg.file)
        local next_quote = M.pick_random(quotes, current_quote)
        current_quote = next_quote
        if not next_quote then
            hover.leave()
            item:set({ drawing = false })
            return
        end
        item:set({
            drawing = true,
            label = { string = next_quote }
        })
        popup_label:set({
            label = { string = next_quote }
        })
    end

    item:subscribe("mouse.clicked", function ()
        reload_quote()
    end)

    item:subscribe("mouse.entered", function ()
        hover.enter()
    end)

    item:subscribe({ "mouse.exited", "mouse.exited.global", "display_change" }, function ()
        hover.leave()
    end)

    item:subscribe("forced", function ()
        reload_quote()
    end)

    reload_quote()
end

return M
