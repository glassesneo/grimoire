local config_dir = assert(os.getenv("SKETCHYBAR_CONFIG_DIR"), "SKETCHYBAR_CONFIG_DIR is not set")
package.path = config_dir .. "/?.lua;" .. package.path

local json = require("dkjson")

local function read_config(path)
    local file = assert(io.open(path, "r"))
    local content = file:read("*a")
    file:close()
    local decoded, _, err = json.decode(content)
    assert(decoded, "failed to decode config.json: " .. tostring(err))
    return decoded
end

local function shell_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local cfg = read_config(config_dir .. "/config.json")
local mcfg = cfg.widgets.media
local cache_path = mcfg.artwork_cache
local source_path = cache_path .. ".source.tmp"
local normalized_path = cache_path .. ".normalized.tmp.png"
local b64_path = cache_path .. ".b64.tmp"

local function dirname(path)
    return path:match("^(.*)/[^/]+$") or "."
end

local function cleanup_temp()
    os.remove(b64_path)
    os.remove(source_path)
    os.remove(normalized_path)
end

local function invalidate_artwork()
    cleanup_temp()
    os.remove(cache_path)
end

local function cache_artwork(artwork_data)
    os.execute("/bin/mkdir -p " .. shell_quote(dirname(cache_path)))
    cleanup_temp()

    local f, open_err = io.open(b64_path, "wb")
    if not f then
        io.stderr:write("sketchybar-media: open failed: " .. tostring(open_err) .. "\n")
        return false
    end
    f:write(artwork_data)
    f:close()

    local decoded = os.execute(
        shell_quote(mcfg.base64) .. " -d -i " .. shell_quote(b64_path) .. " -o " .. shell_quote(source_path)
    )
    if not decoded then
        io.stderr:write("sketchybar-media: base64 decode failed\n")
        cleanup_temp()
        os.remove(cache_path)
        return false
    end

    local resized = os.execute(
        shell_quote(mcfg.sips) .. " --setProperty format png --resampleHeightWidthMax 192 " .. shell_quote(source_path)
            .. " --out " .. shell_quote(normalized_path) .. " >/dev/null"
    )
    if not resized then
        io.stderr:write("sketchybar-media: sips resize failed\n")
        cleanup_temp()
        os.remove(cache_path)
        return false
    end

    local moved, move_err = os.rename(normalized_path, cache_path)
    cleanup_temp()
    if not moved then
        io.stderr:write("sketchybar-media: rename failed: " .. tostring(move_err) .. "\n")
        os.remove(cache_path)
        return false
    end
    return true
end

local function visible_key(state)
    return table.concat({
        tostring(state.playing == true),
        tostring(state.artist or ""),
        tostring(state.title or ""),
        tostring(state.album or ""),
        tostring(state.artworkData or "")
    }, "\0")
end

local function trigger_play(state)
    local payload = json.encode({
        artist = state.artist,
        title = state.title,
        album = state.album
    })
    os.execute(shell_quote(mcfg.sketchybar) .. " --trigger media_stream_play "
            .. shell_quote("PAYLOAD=" .. payload) .. " >/dev/null 2>&1")
end

local function trigger_pause()
    os.execute(shell_quote(mcfg.sketchybar) .. " --trigger media_stream_pause >/dev/null 2>&1")
end

local function handle_state(state, previous_artwork)
    if not state.playing then
        invalidate_artwork()
        trigger_pause()
        return nil
    end

    local artwork = state.artworkData
    if artwork ~= previous_artwork then
        if type(artwork) == "string" and artwork ~= "" then
            cache_artwork(artwork)
        else
            invalidate_artwork()
        end
    end

    trigger_play(state)
    return artwork
end

local function merge_tables(base, patch)
    local merged = {}
    for k, v in pairs(base) do
        merged[k] = v
    end
    for k, v in pairs(patch) do
        merged[k] = v
    end
    return merged
end

invalidate_artwork()

local current = {}
local last_key = nil
local last_artwork = nil

local init_pipe = io.popen(shell_quote(mcfg.media_control) .. " get 2>/dev/null", "r")
if init_pipe then
    local raw = init_pipe:read("*a")
    init_pipe:close()
    local initial = raw and json.decode(raw) or nil
    if type(initial) == "table" then
        current = initial
        last_artwork = handle_state(current, last_artwork)
        last_key = visible_key(current)
    end
end

local stream = assert(io.popen(shell_quote(mcfg.media_control) .. " stream --debounce=100", "r"))
for line in stream:lines() do
    local data = json.decode(line)
    if type(data) == "table" and type(data.payload) == "table" then
        if data.diff then
            current = merge_tables(current, data.payload)
        else
            current = data.payload
        end
        local key = visible_key(current)
        if key ~= last_key then
            last_artwork = handle_state(current, last_artwork)
            last_key = key
        end
    end
end
stream:close()
