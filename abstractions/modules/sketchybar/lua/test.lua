local lua_dir = assert(arg[1], "usage: test.lua <lua_dir>")
package.path = lua_dir .. "/?.lua;" .. package.path

-- Verify syntax of every Lua entrypoint and module.
for _, rel in ipairs({
    "init.lua",
    "media_service.lua",
    "lib/island.lua",
    "widgets/quote.lua",
    "widgets/media.lua",
    "widgets/battery.lua",
    "widgets/datetime.lua"
}) do
    local chunk, err = loadfile(lua_dir .. "/" .. rel)
    assert(chunk, "syntax error in " .. rel .. ": " .. tostring(err))
end

local island = require("lib.island")
local quote = require("widgets.quote")
local media = require("widgets.media")
local battery = require("widgets.battery")
local datetime = require("widgets.datetime")

-- quote: missing file returns empty list
assert(#quote.read_quotes("/nonexistent/sketchybar/quotes.txt") == 0)

-- quote: reads non-empty, non-comment trimmed lines
local tmp_quotes = os.tmpname()
do
    local f = assert(io.open(tmp_quotes, "w"))
    f:write("\n  # comment\n  Stay hungry  \n\nStay foolish\n# trailing\n")
    f:close()
end
local loaded = quote.read_quotes(tmp_quotes)
os.remove(tmp_quotes)
assert(#loaded == 2 and loaded[1] == "Stay hungry" and loaded[2] == "Stay foolish")

-- quote: pick_random handles empty, single, and avoids repeating previous
assert(quote.pick_random({}, nil) == nil)
assert(quote.pick_random({ "Only" }, "Only") == "Only")
assert(quote.pick_random({ "A", "B" }, "A", function () return 1 end) == "B")
assert(quote.pick_random({ "A", "B" }, "B", function () return 1 end) == "A")

-- quote: delay_to_next_interval aligns to :00, :15, :30, :45
assert(math.abs(quote.delay_to_next_interval(0, 0, 15) - 900.05) < 1e-6)
assert(math.abs(quote.delay_to_next_interval(14, 30, 15) - 30.05) < 1e-6)
assert(math.abs(quote.delay_to_next_interval(20, 0, 15) - 600.05) < 1e-6)
assert(math.abs(quote.delay_to_next_interval(59, 59, 15) - 1.05) < 1e-6)

-- media: decode_payload accepts both SbarLua pre-decoded tables and JSON strings
local from_table = media.decode_payload({ title = "Song", artist = "Band", playing = true })
assert(from_table and from_table.title == "Song" and from_table.playing == true)
local from_json = media.decode_payload('{"title":"Song","artist":"Band"}')
assert(from_json and from_json.title == "Song" and from_json.artist == "Band")
assert(media.decode_payload("") == nil)
assert(media.decode_payload(nil) == nil)

-- media: format_label
assert(media.format_label({ title = "Song", artist = "Band" }) == "Song • Band")
assert(media.format_label({ title = "Song" }) == "Song")
assert(media.format_label({ artist = "Band" }) == "Band")
assert(media.format_label({}) == "──")

-- battery: parse_pmset & icon_and_color
local colors = { statusCharging = 1, statusSuccess = 2, statusWarning = 3, statusCaution = 4, statusError = 5 }
local ac = battery.parse_pmset("Now drawing from 'AC Power'\n -InternalBattery-0\t84%; charging; 0:30 remaining")
assert(ac and ac.percentage == 84 and ac.charging == true)
local _, ac_col = battery.icon_and_color(ac, colors)
assert(ac_col == colors.statusCharging)

local bat = battery.parse_pmset(
    "Now drawing from 'Battery Power'\n -InternalBattery-0\t45%; discharging; 3:00 remaining"
)
assert(bat and bat.percentage == 45 and bat.charging == false)
local _, bat_col = battery.icon_and_color(bat, colors)
assert(bat_col == colors.statusWarning)

local low = battery.parse_pmset(
    "Now drawing from 'Battery Power'\n -InternalBattery-0\t8%; discharging; 0:15 remaining"
)
local _, low_col = battery.icon_and_color(low, colors)
assert(low_col == colors.statusError)

assert(battery.parse_pmset("Now drawing from 'AC Power'\n") == nil)

-- datetime: delay_to_next_minute aligns to :00
assert(math.abs(datetime.delay_to_next_minute(0) - 60.05) < 1e-6)
assert(math.abs(datetime.delay_to_next_minute(30) - 30.05) < 1e-6)
assert(math.abs(datetime.delay_to_next_minute(59) - 1.05) < 1e-6)

-- island: hover_controller cancels stale timers on leave
do
    local pending = {}
    local fake_sbar = {
        delay = function (_, fn)
            pending[#pending + 1] = fn
        end
    }
    local shown, hidden = 0, 0
    local hover = island.hover_controller(
        fake_sbar, 0.5,
        function ()
            shown = shown + 1
        end,
        function ()
            hidden = hidden + 1
        end
    )

    hover.enter()
    hover.leave()
    assert(hidden == 1)
    -- Firing the stale timer from the first enter must not show the popup.
    pending[1]()
    assert(shown == 0)

    hover.enter()
    pending[2]()
    assert(shown == 1)
end
