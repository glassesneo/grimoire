local terminal = "com.superlogical.terminal"

local function shell()
    return rex.layout.block { flavor = terminal .. ".shell" }
end

local function window_of(view, block_id)
    for _, window in ipairs(view.windows or {}) do
        for _, layer in ipairs(window.layers or {}) do
            for _, block in ipairs(layer.blocks or {}) do
                if block.block_id == block_id then return window end
            end
        end
    end
    for _, window in ipairs(view.windows or {}) do
        if window.window_id == view.active_window_id then return window end
    end
end

local function runs_nvim(block_id)
    local process = rex.block.call(terminal, "process", { block_id = block_id })
    local foreground = process and process.foreground
    if foreground == nil then return false end
    for _, name in ipairs({
        foreground.name or "",
        foreground.argv0 or "",
        foreground.invoked_path or "",
        foreground.path or ""
    }) do
        if name:match("n?vim[^/]*$") then return true end
    end
    return false
end

rex.action {
    name = "new_home_tab",
    title = "New Tab in Home Directory",
    run = function (ctx)
        local created, err = rex.session.new_window { layout = shell(), focus = true }
        if created == nil then error(err, 0) end
        -- Rex runs init.lua on the client's local server, so session.select only
        -- resolves sessions on that server. For a remote session, fetch the view
        -- to sync the client's remote stream before selecting the appended tab.
        if ctx.server == nil and ctx.session_id ~= nil then
            rex.client.queue("session.select", {
                session_id = ctx.session_id,
                window_id = created.window_id
            })
        else
            rex.session.view {}
            rex.client.queue("client.tab.goto", { index = -1 })
        end
    end
}

rex.action {
    name = "toggle_floating",
    title = "Toggle Floating Panes",
    run = function (ctx)
        local view, err = rex.session.view {}
        if view == nil then error(err, 0) end
        local window = window_of(view, ctx.block_id)
        if window == nil then return end
        local floating, shown = {}, false
        for _, layer in ipairs(window.layers or {}) do
            if layer.kind ~= "tiled" then
                table.insert(floating, layer)
                shown = shown or layer.state ~= "minimized"
            end
        end
        if #floating == 0 then
            rex.client.queue("pane.new_floating")
            return
        end
        for index, layer in ipairs(floating) do
            if shown then
                if layer.state ~= "minimized" then
                    local _, layer_err = rex.session.set_layer_state { layer_id = layer.layer_id, state = "minimized" }
                    if layer_err ~= nil then error(layer_err, 0) end
                end
            else
                local _, layer_err = rex.session.set_layer_state {
                    layer_id = layer.layer_id,
                    state = "normal",
                    focus = index == #floating
                }
                if layer_err ~= nil then error(layer_err, 0) end
            end
        end
    end
}

rex.action {
    name = "smart_focus",
    title = "Focus Pane (pass through to Neovim)",
    args = { direction = "string", key = "string" },
    repeats = true,
    run = function (ctx, args)
        if ctx.block_id ~= nil and runs_nvim(ctx.block_id) then
            rex.client.queue("pane.send_key", { key = args.key })
        else
            rex.client.queue("pane.focus", { direction = args.direction, wrap = false })
        end
    end
}

-- Rex resolves bindings as a stack per key and falls through to client defaults
-- when the top action is unavailable, so remove replaced and unused defaults first.
for _, key in ipairs({
    "ctrl+tab",
    "ctrl+shift+tab",
    "shift+cmd+[",
    "shift+cmd+]",
    "cmd+[",
    "cmd+]",
    "cmd+t",
    "cmd+d",
    "shift+cmd+d",
    "cmd+enter",
    "shift+cmd+left",
    "shift+cmd+right",
    "shift+cmd+up",
    "shift+cmd+down",
    "alt+cmd+left",
    "alt+cmd+right",
    "alt+cmd+up",
    "alt+cmd+down",
    "alt+shift+cmd+left",
    "alt+shift+cmd+right",
    "alt+shift+cmd+up",
    "alt+shift+cmd+down",
    "alt+cmd+m",
    "alt+shift+cmd+enter",
    "shift+cmd+enter",
    "shift+cmd+u",
    "alt+shift+cmd+u",
    "shift+cmd+s",
    "alt+cmd+t",
    "alt+shift+cmd+t",
    "shift+cmd+.",
    "ctrl+shift+up",
    "ctrl+shift+down",
    "cmd+pageup",
    "cmd+pagedown",
    "cmd+home",
    "cmd+end"
}) do
    rex.unbind(key)
end

rex.bind("cmd+[", "client.tab.previous")
rex.bind("cmd+]", "client.tab.next")
rex.bind("cmd+t", "new_home_tab")

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
    rex.bind("alt+" .. key, "smart_focus", { direction = direction, key = "alt+" .. key })
    rex.bind("alt+shift+" .. key, "pane.move", { direction = direction })
    rex.bind("ctrl+alt+" .. key, "pane.split", { direction = direction })
end

rex.bind("alt+f", "toggle_floating")
rex.bind("alt+z", "pane.zoom")
