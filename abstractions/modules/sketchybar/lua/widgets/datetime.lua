local M = {}

function M.delay_to_next_minute(sec)
    local remaining = (60 - sec) + 0.05
    if remaining < 0.1 then
        return 0.1
    end
    return remaining
end

function M.setup(sbar, cfg, slot)
    local wcfg = cfg.widgets.datetime
    local colors = cfg.colors
    local generation = 0

    local item = sbar.add("item", "datetime", {
        position = slot,
        icon = { drawing = false },
        label = {
            font = {
                family = cfg.fonts.label,
                style = "Bold Italic",
                size = 15.0
            },
            color = colors.accent
        }
    })

    local function schedule_tick(gen)
        if gen ~= generation then
            return
        end
        item:set({
            label = { string = os.date(wcfg.format) }
        })
        local sec = tonumber(os.date("%S")) or 0
        sbar.delay(M.delay_to_next_minute(sec), function ()
            schedule_tick(gen)
        end)
    end

    local function resync()
        generation = generation + 1
        schedule_tick(generation)
    end

    item:subscribe({ "forced", "system_woke" }, resync)
    resync()
end

return M
