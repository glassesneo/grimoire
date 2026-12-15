local json = require("dkjson")

local M = {}

local function parse_colors(raw)
    local parsed = {}
    for k, v in pairs(raw) do
        if type(v) == "table" then
            local list = {}
            for i, elem in ipairs(v) do
                list[i] = tonumber(elem)
            end
            parsed[k] = list
        else
            parsed[k] = tonumber(v)
        end
    end
    return parsed
end

local function read_json(path)
    local file = assert(io.open(path, "r"))
    local content = file:read("*a")
    file:close()
    local decoded, _, err = json.decode(content)
    assert(decoded, "failed to decode config.json: " .. tostring(err))
    return decoded
end

function M.load(config_dir)
    local injected = read_json(config_dir .. "/config.json")
    return {
        bar = {
            position = "top",
            topmost = "on",
            height = 32,
            y_offset = 2,
            notch_width = 200
        },
        fonts = injected.fonts,
        colors = parse_colors(injected.colors),
        layout = {
            left = { "quote" },
            center = {},
            q = {},
            e = {},
            right = { "media", "battery", "datetime" }
        },
        widgets = {
            quote = {
                file = injected.paths.quote_file,
                display = "1",
                max_width = 48,
                scroll_speed = 8.0,
                popup_width = 48,
                hover_delay = 0.5,
                interval_minutes = 15,
                display_seconds = 120
            },
            media = {
                display = "1",
                max_width = 36,
                scroll_speed = 10.0,
                hover_delay = 0.5,
                artwork_cache = injected.paths.artwork_cache,
                media_control = injected.paths.media_control,
                sketchybar = injected.paths.sketchybar,
                sips = "/usr/bin/sips",
                base64 = "/usr/bin/base64"
            },
            battery = {
                update_freq = 300,
                pmset = "/usr/bin/pmset"
            },
            datetime = {
                format = "%m/%d (%a) %H:%M"
            }
        }
    }
end

return M
