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
        return "\u{1002E6}", colors.statusCharging
    end
    local pct = state.percentage
    if pct >= 91 then
        return "\u{1006E8}", colors.statusSuccess
    elseif pct >= 61 then
        return "\u{100EB8}", colors.statusSuccess
    elseif pct >= 31 then
        return "\u{100EB6}", colors.statusWarning
    elseif pct >= 11 then
        return "\u{1006E9}", colors.statusCaution
    end
    return "\u{1006EA}", colors.statusError
end

function M.setup(sbar, cfg, slot)
    local wcfg = cfg.widgets.battery
    local colors = cfg.colors

    local item = sbar.add("item", "battery", {
        position = slot,
        update_freq = wcfg.update_freq,
        icon = {
            font = {
                family = cfg.fonts.mono,
                style = "Regular",
                size = 14.0
            }
        },
        label = {
            font = {
                family = cfg.fonts.text,
                style = "Bold",
                size = 15.0
            }
        }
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
                icon = { string = tostring(state.percentage) .. "%" },
                label = {
                    string = icon,
                    color = color
                }
            })
        end)
    end

    item:subscribe({ "routine", "forced", "system_woke", "power_source_change" }, update)
    update()
end

return M
