local lua_dir = assert(arg[1], "usage: test.lua <lua_dir>")
package.path = lua_dir .. "/?.lua;" .. package.path

-- Verify syntax of every Lua entrypoint and module.
for _, rel in ipairs({
    "config.lua",
    "init.lua",
    "media_service.lua",
    "lib/island.lua",
    "lib/text.lua",
    "widgets/quote.lua",
    "widgets/media.lua",
    "widgets/battery.lua",
    "widgets/datetime.lua"
}) do
    local chunk, err = loadfile(lua_dir .. "/" .. rel)
    assert(chunk, "syntax error in " .. rel .. ": " .. tostring(err))
end

local config = require("config")
local island = require("lib.island")
local text_lib = require("lib.text")
local quote = require("widgets.quote")
local media = require("widgets.media")
local battery = require("widgets.battery")
local datetime = require("widgets.datetime")

-- config: load parses hex ARGB colors and combines injected boundaries with Lua defaults
do
    local tmp_dir = os.tmpname()
    os.remove(tmp_dir)
    assert(os.execute("mkdir -p " .. tmp_dir))
    local f = assert(io.open(tmp_dir .. "/config.json", "w"))
    f:write(
        [[{
        "fonts": {"icon": "Maple", "label": "Maple"},
        "colors": {"textPrimary": "0xffe0def4", "quoteAccents": ["0xffeb6f92", "0xfff6c177"]},
        "paths": {
            "quote_file": "/tmp/quotes.txt",
            "artwork_cache": "/tmp/artwork.png",
            "media_control": "/bin/media-control",
            "sketchybar": "/bin/sketchybar"
        }
    }]]
    )
    f:close()
    local loaded_cfg = config.load(tmp_dir)
    os.remove(tmp_dir .. "/config.json")
    os.remove(tmp_dir)
    assert(loaded_cfg.bar.height == 32)
    assert(loaded_cfg.fonts.icon == "Maple")
    assert(loaded_cfg.colors.textPrimary == 0xffe0def4)
    assert(#loaded_cfg.colors.quoteAccents == 2 and loaded_cfg.colors.quoteAccents[2] == 0xfff6c177)
    assert(loaded_cfg.widgets.quote.file == "/tmp/quotes.txt")
    assert(loaded_cfg.widgets.media.artwork_cache == "/tmp/artwork.png")
end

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

-- text: display_width counts CJK characters as 2 and ASCII as 1
assert(text_lib.display_width("") == 0)
assert(text_lib.display_width("Stay hungry") == 11)
assert(text_lib.display_width("千里の道") == 8)
assert(text_lib.display_width("Go言語!") == 7)

-- text: wrap_lines fills each line greedily up to max_width instead of breaking early at punctuation
do
    local single = text_lib.wrap_lines("Stay hungry, stay foolish.", 48)
    assert(#single == 1 and single[1] == "Stay hungry, stay foolish.")

    local empty = text_lib.wrap_lines("   ", 48)
    assert(#empty == 0)

    -- Punctuation mid-line must NOT force an early break in prose popup wrapping
    local jp = "未来のことで心を悩ますな。今できることに集中して、一歩ずつ進もう。"
    local lines = text_lib.wrap_lines(jp, 40)
    assert(#lines == 2, "expected 2 lines, got " .. tostring(#lines))
    assert(lines[1] == "未来のことで心を悩ますな。今できることに")
    assert(lines[2] == "集中して、一歩ずつ進もう。")
    for _, line in ipairs(lines) do
        assert(text_lib.display_width(line) <= 40)
    end
end

-- text: wrap_lines avoids orphaning punctuation at the start of the next line
do
    -- 6 CJK chars = 12 cols, followed by '。' at col 13-14: pulls 1 char back so '。' doesn't start line 2
    local jp = "あいうえおか。きく"
    local lines = text_lib.wrap_lines(jp, 12)
    assert(#lines == 2)
    assert(lines[1] == "あいうえお")
    assert(lines[2] == "か。きく")
end

-- text: wrap_lines keeps English words intact at spaces and makes progress on tiny limits
do
    local en = "Stay hungry, stay foolish, and keep building things that matter."
    local lines = text_lib.wrap_lines(en, 32)
    assert(#lines == 3, "expected 3 lines, got " .. tostring(#lines))
    assert(lines[1] == "Stay hungry, stay foolish, and")
    assert(lines[2] == "keep building things that")
    assert(lines[3] == "matter.")
    for _, line in ipairs(lines) do
        assert(text_lib.display_width(line) <= 32)
    end

    local tiny = text_lib.wrap_lines("あい", 1)
    assert(#tiny == 2 and tiny[1] == "あ" and tiny[2] == "い")
end

-- text: scroll_layout normalizes viewport width and linear scroll speed across Japanese and English
do
    -- 13 JP chars = 26 cols fits inside 48 cols without scrolling
    local short_jp = text_lib.scroll_layout("未来のことで心を悩ますな。", 48, 8.0)
    assert(short_jp.needs_scroll == false)
    assert(short_jp.max_chars == 13)
    assert(short_jp.viewport_width == 26)

    -- Long Japanese (66 cols) and long English (64 cols) under max_width = 48 get identical viewport width (48)
    -- and identical scroll_duration (48 * 60 / 8 = 360 ticks -> 8.0 cols/sec)
    local long_jp = text_lib.scroll_layout(
        "未来のことで心を悩ますな。今できることに集中して、一歩ずつ進もう。", 48, 8.0
    )
    local long_en = text_lib.scroll_layout("Stay hungry, stay foolish, and keep building things that matter.", 48, 8.0)
    assert(long_jp.needs_scroll == true and long_en.needs_scroll == true)
    assert(long_jp.max_chars == 24 and long_en.max_chars == 48)
    assert(long_jp.viewport_width == 48 and long_en.viewport_width == 48)
    assert(long_jp.scroll_duration == 360 and long_en.scroll_duration == 360)

    -- Faster speed yields shorter scroll_duration proportionally
    local fast_en = text_lib.scroll_layout("Stay hungry, stay foolish, and keep building things that matter.", 36, 10.0)
    assert(fast_en.max_chars == 36 and fast_en.scroll_duration == 216)

    -- Single width-2 char under max_width = 1 does not trigger scroll
    local single_cjk = text_lib.scroll_layout("あ", 1, 8.0)
    assert(single_cjk.needs_scroll == false and single_cjk.max_chars == 1)
end

-- quote: should_show_popup opens only while expanded and truncated/scrolling
assert(quote.should_show_popup("未来のことで心を悩ますな。", 48, true) == false)
assert(quote.should_show_popup("未来のことで心を悩ますな。", 20, true) == true)
assert(quote.should_show_popup("未来のことで心を悩ますな。", 48, false) == false)
assert(quote.should_show_popup("未来のことで心を悩ますな。", 20, false) == false)
assert(quote.should_show_popup("", 48, true) == false)

-- quote: pick_accent selects from palette and avoids repeating previous accent
do
    local palette = { 0xffeb6f92, 0xfff6c177, 0xff9ccfd8 }
    local first = quote.pick_accent(palette, "Stay hungry", nil)
    assert(first == palette[1] or first == palette[2] or first == palette[3])
    local second = quote.pick_accent(palette, "Stay hungry", first)
    assert(second ~= first)
    assert(quote.pick_accent({ 0xffeb6f92 }, "Any", 0xffeb6f92) == 0xffeb6f92)
end

-- quote: item_order_for_slot keeps bar-body visual left-to-right across LTR and RTL slots
do
    local q_order = quote.item_order_for_slot("q")
    assert(#q_order == 2 and q_order[1] == "body" and q_order[2] == "bar")
    local right_order = quote.item_order_for_slot("right")
    assert(#right_order == 2 and right_order[1] == "body" and right_order[2] == "bar")
    local left_order = quote.item_order_for_slot("left")
    assert(#left_order == 2 and left_order[1] == "bar" and left_order[2] == "body")
end

-- quote: popup_align_for_slot aligns cleanly per slot and expansion state
assert(quote.popup_align_for_slot("q", true) == "left")
assert(quote.popup_align_for_slot("q", false) == "right")
assert(quote.popup_align_for_slot("left", false) == "left")
assert(quote.popup_align_for_slot("center", true) == "center")

-- quote: setup builds callout slab, rotates accents, suppresses popup for non-scrolling quotes, and retracts cleanly
do
    local added = {}
    local items_by_name = {}
    local timers = {}

    local function deep_merge(dst, src)
        for k, v in pairs(src) do
            if type(v) == "table" and type(dst[k]) == "table" then
                deep_merge(dst[k], v)
            else
                dst[k] = v
            end
        end
    end

    local fake_sbar = {
        add = function (kind, name, arg3, arg4)
            local props = (kind == "bracket") and arg4 or arg3
            local members = (kind == "bracket") and arg3 or nil
            local state = { kind = kind, name = name, members = members, props = {}, handlers = {} }
            if props then
                deep_merge(state.props, props)
            end
            local handle = {
                name = name,
                set = function (_, patch)
                    deep_merge(state.props, patch)
                end,
                subscribe = function (_, events, fn)
                    if type(events) == "table" then
                        for _, ev in ipairs(events) do
                            state.handlers[ev] = fn
                        end
                    else
                        state.handlers[events] = fn
                    end
                end
            }
            added[#added + 1] = state
            items_by_name[name] = state
            return handle
        end,
        animate = function (_, _, fn)
            fn()
        end,
        delay = function (sec, fn)
            timers[#timers + 1] = { delay = sec, fn = fn }
        end
    }

    local short_quote = "未来のことで心を悩ますな。"
    local long_quote = "未来のことで心を悩ますな。今できることに集中して、一歩ずつ着実に進んでいこう。"
    local tmp = os.tmpname()
    do
        local f = assert(io.open(tmp, "w"))
        f:write(short_quote .. "\n")
        f:close()
    end

    local cfg = {
        bar = { height = 32 },
        fonts = { icon = "Maple Mono NF JP", label = "Maple Mono NF JP" },
        colors = {
            textPrimary = 0xffe0def4,
            textMuted = 0xff6e6a86,
            accent = 0xff9ccfd8,
            quoteSurface = 0xcc191724,
            quoteIdle = 0x706e6a86,
            quoteAccents = { 0xffeb6f92, 0xfff6c177, 0xff9ccfd8, 0xffc4a7e7, 0xffebbcba }
        },
        widgets = {
            quote = {
                file = tmp,
                display = "1",
                max_width = 48,
                scroll_speed = 8.0,
                popup_width = 40,
                hover_delay = 0.5,
                interval_minutes = 15,
                display_seconds = 120
            }
        }
    }

    quote.setup(fake_sbar, cfg, "left")

    -- Items added in left order: bar, body, then borderless callout bracket quote.island
    assert(added[1].name == "quote.bar")
    assert(added[2].name == "quote.body")
    assert(added[3].kind == "bracket" and added[3].name == "quote.island")

    -- Initial reveal shows vertical accent bar + borderless callout slab; short quote does NOT scroll
    assert(items_by_name["quote.bar"].props.drawing == true)
    assert(items_by_name["quote.bar"].props.icon.background.height == 18)
    local first_accent = items_by_name["quote.bar"].props.icon.background.color
    assert(first_accent ~= cfg.colors.quoteIdle)
    assert(items_by_name["quote.body"].props.drawing == true)
    assert(items_by_name["quote.body"].props.scroll_texts == false)
    assert(items_by_name["quote.body"].props.label.max_chars == 13)
    assert(items_by_name["quote.island"].props.background.drawing == true)
    assert(items_by_name["quote.island"].props.background.color == cfg.colors.quoteSurface)
    assert(items_by_name["quote.island"].props.background.border_width == 0)
    assert(items_by_name["quote.island"].props.background.height == 26)

    -- Hovering while expanded on a short (non-scrolling) quote must NOT open popup
    local before_hover = #timers
    items_by_name["quote.body"].handlers["mouse.entered"]()
    assert(#timers > before_hover)
    timers[#timers].fn()
    assert(items_by_name["quote.bar"].props.popup.drawing == false)

    -- Switch file to a long quote (> max_width), click WITHOUT re-hovering:
    -- accent rotates, scroll_texts turns on with normalized max_chars/duration, and popup opens
    do
        local f = assert(io.open(tmp, "w"))
        f:write(long_quote .. "\n")
        f:close()
    end
    local before_click = #timers
    items_by_name["quote.bar"].handlers["mouse.clicked"]()
    os.remove(tmp)

    local second_accent = items_by_name["quote.bar"].props.icon.background.color
    assert(second_accent ~= first_accent)
    assert(items_by_name["quote.body"].props.scroll_texts == true)
    assert(items_by_name["quote.body"].props.label.max_chars == 24)
    assert(items_by_name["quote.body"].props.label.scroll_duration == 360)

    local hover_timer = nil
    for i = before_click + 1, #timers do
        if timers[i].delay == 0.5 then
            hover_timer = timers[i]
        end
    end
    assert(hover_timer, "expected hover timer to reschedule while cursor stays hovered")
    hover_timer.fn()
    assert(items_by_name["quote.bar"].props.popup.drawing == true)
    assert(items_by_name["quote.bar"].props.popup.height == 22)
    assert(
        items_by_name["quote.bar"].props.popup.background.border_color == ((second_accent & 0x00ffffff) | 0xcc000000)
    )
    assert(items_by_name["quote.popup.1"].props.drawing == true)
    assert(items_by_name["quote.popup.1"].props.background.height == 28)
    assert(items_by_name["quote.popup.1"].props.label.y_offset == -3)
    assert(items_by_name["quote.popup.1"].props.label.padding_left == 10)
    assert(items_by_name["quote.popup.1"].props.label.padding_right == 10)
    assert(items_by_name["quote.popup.2"].props.drawing == true)
    assert(items_by_name["quote.popup.2"].props.background.height == 28)
    assert(items_by_name["quote.popup.2"].props.label.y_offset == 3)

    -- Auto-collapse retracts slab/body and shrinks accent bar to quiet idle dash
    local collapse_timer = nil
    for i = #timers, 1, -1 do
        if timers[i].delay == 120 then
            collapse_timer = timers[i]
            break
        end
    end
    assert(collapse_timer)
    local before_collapse = #timers
    collapse_timer.fn()
    assert(#timers > before_collapse)
    timers[#timers].fn()
    assert(items_by_name["quote.body"].props.drawing == false)
    assert(items_by_name["quote.body"].props.scroll_texts == false)
    assert(items_by_name["quote.island"].props.background.drawing == false)
    assert(items_by_name["quote.bar"].props.drawing == true)
    assert(items_by_name["quote.bar"].props.icon.background.height == 8)
    assert(items_by_name["quote.bar"].props.icon.background.color == cfg.colors.quoteIdle)

    -- Hovering the retracted idle bar highlights it without opening a popup (even for a long quote)
    local before_idle_hover = #timers
    items_by_name["quote.bar"].handlers["mouse.entered"]()
    assert(items_by_name["quote.bar"].props.icon.background.height == 12)
    assert(items_by_name["quote.bar"].props.icon.background.color == second_accent)
    for i = before_idle_hover + 1, #timers do
        timers[i].fn()
    end
    assert(items_by_name["quote.bar"].props.popup.drawing == false)
end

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

-- media: setup applies shared display-width max_chars and proportional scroll_duration on play
do
    local items_by_name = {}
    local set_log = {}

    local function deep_merge(dst, src)
        for k, v in pairs(src) do
            if type(v) == "table" and type(dst[k]) == "table" then
                deep_merge(dst[k], v)
            else
                dst[k] = v
            end
        end
    end

    local fake_sbar = {
        add = function (kind, name, props)
            if kind == "event" then
                return
            end
            local state = { name = name, props = {}, handlers = {} }
            if props then
                deep_merge(state.props, props)
            end
            items_by_name[name] = state
            return {
                name = name,
                set = function (_, patch)
                    set_log[#set_log + 1] = { name = name, patch = patch }
                    deep_merge(state.props, patch)
                end,
                subscribe = function (_, events, fn)
                    if type(events) == "table" then
                        for _, ev in ipairs(events) do
                            state.handlers[ev] = fn
                        end
                    else
                        state.handlers[events] = fn
                    end
                end
            }
        end,
        animate = function (_, _, fn)
            fn()
        end,
        delay = function () end,
        exec = function (_, cb)
            cb("", 1)
        end
    }

    local cfg = {
        colors = {
            islandSurface = 0x2626233a,
            islandBorder = 0x406e6a86,
            activeIndicator = 0x50eb6f92
        },
        widgets = {
            media = {
                display = "1",
                max_width = 36,
                scroll_speed = 10.0,
                hover_delay = 0.5,
                artwork_cache = "/nonexistent/artwork.png",
                media_control = "/usr/bin/false"
            }
        }
    }

    media.setup(fake_sbar, cfg, "right")

    -- Short track fits inside 36 cols: no scroll
    items_by_name["media"].handlers["media_stream_play"]({
        PAYLOAD = { title = "夜に駆ける", artist = "YOASOBI" }
    })
    assert(items_by_name["media"].props.scroll_texts == false)
    assert(items_by_name["media"].props.label.string == "夜に駆ける • YOASOBI")

    -- Long Japanese track (> 36 cols): max_chars updates before label.string and scrolls at 10 cols/sec
    local before_play = #set_log
    items_by_name["media"].handlers["media_stream_play"]({
        PAYLOAD = { title = "アイドル (Anime Edit Version)", artist = "YOASOBI & Friends" }
    })
    assert(items_by_name["media"].props.scroll_texts == true)
    assert(items_by_name["media"].props.label.max_chars < 36)
    assert(items_by_name["media"].props.label.scroll_duration == 216)

    local max_chars_idx, string_idx = nil, nil
    for i = before_play + 1, #set_log do
        local p = set_log[i].patch
        if set_log[i].name == "media" and p.label then
            if p.label.max_chars and not max_chars_idx then
                max_chars_idx = i
            end
            if p.label.string and not string_idx then
                string_idx = i
            end
        end
    end
    assert(max_chars_idx and string_idx and max_chars_idx < string_idx)
end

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
