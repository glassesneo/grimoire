local M = {}

function M.parse_pmset(output)
    if type(output) ~= "string" then
        return nil
    end
    local pct = output:match("(%d+)%%;")
    if not pct then
        return nil
    end
    local charging = output:find("AC Power", 1, true) ~= nil
    return { percentage = tonumber(pct), charging = charging }
end

function M.icon_and_color(state, colors)
    if state.charging then
        return "\u{f0e7}", colors.statusCharging
    end
    local pct = state.percentage
    if pct >= 91 then
        return "\u{f240}", colors.statusSuccess
    elseif pct >= 61 then
        return "\u{f241}", colors.statusSuccess
    elseif pct >= 31 then
        return "\u{f242}", colors.statusWarning
    elseif pct >= 11 then
        return "\u{f243}", colors.statusCaution
    end
    return "\u{f244}", colors.statusError
end

function M.setup(sbar, cfg, slot)
    local wcfg = cfg.widgets.battery
    local colors = cfg.colors

    local item = sbar.add("item", "battery", {
        position = slot,
        update_freq = wcfg.update_freq
    })

    local function update()
        sbar.exec(string.format("%q -g batt", wcfg.pmset), function (output)
            local state = M.parse_pmset(output)
            if not state then
                item:set({ drawing = false })
                return
            end
            local icon, color = M.icon_and_color(state, colors)
            item:set({
                drawing = true,
                icon = {
                    string = icon,
                    color = color
                },
                label = { string = tostring(state.percentage) .. "%" }
            })
        end)
    end

    item:subscribe({ "routine", "forced", "system_woke", "power_source_change" }, update)
    update()
end

return M
