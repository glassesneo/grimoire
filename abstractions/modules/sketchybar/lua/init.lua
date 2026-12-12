local config_dir = assert(os.getenv("SKETCHYBAR_CONFIG_DIR"), "SKETCHYBAR_CONFIG_DIR is not set")
package.path = config_dir .. "/?.lua;" .. package.path

local json = require("dkjson")
local sbar = require("sketchybar")

local function read_config(path)
    local file = assert(io.open(path, "r"))
    local content = file:read("*a")
    file:close()
    local decoded, _, err = json.decode(content)
    assert(decoded, "failed to decode config.json: " .. tostring(err))
    return decoded
end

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

local cfg = read_config(config_dir .. "/config.json")
cfg.colors = parse_colors(cfg.colors)

local widget_modules = {
    quote = require("widgets.quote"),
    media = require("widgets.media"),
    battery = require("widgets.battery"),
    datetime = require("widgets.datetime")
}

sbar.begin_config()

sbar.bar({
    position = cfg.bar.position,
    topmost = cfg.bar.topmost,
    height = cfg.bar.height,
    y_offset = cfg.bar.y_offset,
    notch_width = cfg.bar.notch_width,
    color = 0x00000000
})

sbar.default({
    padding_left = 4,
    padding_right = 4,
    icon = {
        font = {
            family = cfg.fonts.icon,
            style = "Regular",
            size = 17.0
        },
        color = cfg.colors.textPrimary
    },
    label = {
        font = {
            family = cfg.fonts.label,
            style = "Regular",
            size = 14.0
        },
        color = cfg.colors.textPrimary,
        padding_left = 4,
        padding_right = 4
    }
})

local slot_order = { "left", "center", "q", "e", "right" }
for _, slot in ipairs(slot_order) do
    local entries = cfg.layout[slot] or {}
    if slot == "right" or slot == "q" then
        for i = #entries, 1, -1 do
            widget_modules[entries[i]].setup(sbar, cfg, slot)
        end
    else
        for i = 1, #entries do
            widget_modules[entries[i]].setup(sbar, cfg, slot)
        end
    end
end

sbar.end_config()
sbar.event_loop()
