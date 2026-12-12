local json = require("dkjson")
local island = require("lib.island")
local text_lib = require("lib.text")

local M = {}

function M.decode_payload(value)
    if type(value) == "table" then
        return value
    end
    if type(value) == "string" and value ~= "" then
        local decoded = json.decode(value)
        if type(decoded) == "table" then
            return decoded
        end
    end
    return nil
end

function M.format_label(payload)
    local title = payload.title or ""
    local artist = payload.artist or ""
    if title ~= "" and artist ~= "" then
        return title .. " • " .. artist
    elseif title ~= "" then
        return title
    elseif artist ~= "" then
        return artist
    end
    return "──"
end

local function file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

function M.setup(sbar, cfg, slot)
    local wcfg = cfg.widgets.media
    local colors = cfg.colors
    local playing = false

    sbar.add("event", "media_stream_play")
    sbar.add("event", "media_stream_pause")

    local popup = island.popup(colors, "center")
    popup.horizontal = true
    popup.background.image = { drawing = false, scale = 1.0, corner_radius = 12, padding_left = 6, padding_right = 6 }

    local initial_layout = text_lib.scroll_layout("──", wcfg.max_width, wcfg.scroll_speed)
    local item = sbar.add("item", "media", {
        position = slot,
        display = wcfg.display,
        padding_right = 12,
        blur_radius = 12,
        icon = {
            string = "\u{f001}",
            padding_left = 8,
            padding_right = 8
        },
        label = {
            string = "──",
            max_chars = initial_layout.max_chars,
            padding_right = 10,
            scroll_duration = initial_layout.scroll_duration
        },
        scroll_texts = false,
        background = island.background(colors),
        popup = popup
    })

    sbar.add("item", "media.artwork-anchor", {
        position = "popup." .. item.name,
        drawing = false,
        width = 0,
        icon = { drawing = false },
        label = { drawing = false }
    })

    local function disable_artwork()
        item:set({
            popup = {
                drawing = false,
                background = { image = { drawing = false } }
            }
        })
    end

    local function refresh_artwork(show_popup)
        if playing and file_exists(wcfg.artwork_cache) then
            item:set({
                popup = {
                    background = {
                        image = wcfg.artwork_cache
                    }
                }
            })
            item:set({
                popup = {
                    background = {
                        image = { drawing = true }
                    }
                }
            })
            if show_popup then
                item:set({
                    popup = { drawing = true }
                })
            end
        else
            disable_artwork()
        end
    end

    local hover = island.hover_controller(
        sbar, wcfg.hover_delay,
        function ()
            refresh_artwork(true)
        end,
        function ()
            item:set({ popup = { drawing = false } })
        end
    )

    local function show_media(label)
        playing = true
        local layout = text_lib.scroll_layout(label, wcfg.max_width, wcfg.scroll_speed)
        item:set({
            icon = { string = "\u{f001}" },
            scroll_texts = layout.needs_scroll,
            label = {
                max_chars = layout.max_chars,
                scroll_duration = layout.scroll_duration
            }
        })
        sbar.animate("tanh", 32, function ()
            item:set({
                label = { string = label },
                background = { border_color = colors.activeIndicator }
            })
        end)
        refresh_artwork(false)
    end

    local function hide_media()
        playing = false
        hover.leave()
        disable_artwork()
        local idle_layout = text_lib.scroll_layout("──", wcfg.max_width, wcfg.scroll_speed)
        item:set({
            scroll_texts = false,
            label = {
                max_chars = idle_layout.max_chars,
                scroll_duration = idle_layout.scroll_duration
            }
        })
        sbar.animate("tanh", 30, function ()
            item:set({
                label = { string = "──" },
                background = { border_color = colors.islandBorder }
            })
        end)
    end

    local function query_current()
        sbar.exec(string.format("%q get", wcfg.media_control), function (output, exit_code)
            if exit_code ~= 0 then
                hide_media()
                return
            end
            local state = M.decode_payload(output)
            if state and state.playing then
                show_media(M.format_label(state))
            else
                hide_media()
            end
        end)
    end

    item:subscribe("media_stream_play", function (env)
        local payload = M.decode_payload(env.PAYLOAD)
        if payload then
            show_media(M.format_label(payload))
        end
    end)

    item:subscribe("media_stream_pause", function ()
        hide_media()
    end)

    item:subscribe("forced", function ()
        query_current()
    end)

    item:subscribe("mouse.entered", function ()
        hover.enter()
    end)

    item:subscribe({ "mouse.exited", "mouse.exited.global", "display_change" }, function ()
        hover.leave()
    end)

    query_current()
end

return M
