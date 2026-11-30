local M = {}

function M.background(colors)
    return {
        drawing = true,
        color = colors.islandSurface,
        corner_radius = 12,
        height = 28,
        border_width = 2,
        border_color = colors.islandBorder
    }
end

function M.popup(colors, align)
    return {
        drawing = false,
        align = align or "center",
        y_offset = 8,
        blur_radius = 12,
        background = {
            drawing = true,
            color = colors.islandSurface,
            corner_radius = 14,
            border_width = 2,
            border_color = colors.islandBorder
        }
    }
end

function M.hover_controller(sbar, delay, on_show, on_hide)
    local generation = 0
    return {
        enter = function ()
            generation = generation + 1
            local current = generation
            if delay <= 0 then
                on_show()
                return
            end
            sbar.delay(delay, function ()
                if generation == current then
                    on_show()
                end
            end)
        end,
        leave = function ()
            generation = generation + 1
            on_hide()
        end
    }
end

return M
