# SketchyBar Agent Guidance

This file owns agent work rules for the `sketchybar` module, its submodules, and its Lua widgets.

## Module Structure and Colors

- `sketchybarLua` in `default.nix` installs Lua files explicitly in `installPhase`, and `lua/test.lua` syntax-checks an explicit list of files. Register every new file under `lua/`, `lua/lib/`, or `lua/widgets/` in both places.
- Map theme-driven color options in `colorscheme/default.nix` from cross-scheme `palette` fields (`background`, `foreground`, `ansi.*`) so the bar works with any held color scheme. `lua/config.lua`'s `load` converts both single `0xAARRGGBB` strings and lists of them into integers. Reserve unmapped color defaults for hardware-fixed surfaces (such as a black display notch).

## SketchyBar and SbarLua Runtime Constraints

- Keep every item and bracket `background.height <= bar.height`. SketchyBar's `background_calculate_bounds` computes `y - height / 2` in unsigned `uint32_t`, so heights exceeding the bar height underflow off-screen and render invisible.
- When updating both `label.max_chars` and `label.string`, set `max_chars` (and `scroll_duration`) in a separate `:set()` call before setting `string`. SbarLua serializes Lua tables in arbitrary key order, and SketchyBar's `text_set_max_chars` skips recomputing truncated width when `strlen(string) <= max_chars`.
- Do not enable `label.shadow` on items with `scroll_texts = true`; SketchyBar's `text_draw` omits the scroll offset when drawing text shadows.
- Use `lua/lib/text.lua`'s `scroll_layout` for horizontally scrolling labels instead of raw `max_chars` / `scroll_duration` options. SketchyBar counts UTF-8 codepoints for `max_chars` and treats `scroll_duration` as 60 Hz ticks across the visible viewport width, so unnormalized settings make CJK text roughly twice as wide and twice as fast as ASCII.
- Slots `q` and `right` lay out items right-to-left (first added sits closest to the notch or right edge), while `left`, `center`, and `e` lay out left-to-right. Multi-item widgets must reverse member creation order in `q` and `right` to preserve visual left-to-right order, and align popups away from the notch or screen edge.
- `y_offset` is positive upward and negative downward. Popup rows use `max(item_height, popup.height)`; lower `popup.height` to tighten inter-row leading, and use a transparent `background.height` with opposing `label.y_offset` on edge rows when outer top/bottom padding must differ from inter-row spacing. Account for `sbar.default`'s item-level horizontal padding when tuning label padding.

## Interaction Conventions

- Keep `hover` non-destructive and supplemental (show detail popups only while content is active and truncated or condensed; use a subtle highlight only while idle/retracted), leaving state-changing actions to clicks.
- Track hover state explicitly whenever clicks or timers can change content under a stationary cursor; `mouse.entered` is edge-triggered and will not re-fire on in-place updates.
- For multi-item widgets sharing a popup, guard `mouse.exited` with a brief grace delay cancelled by `mouse.entered` on any sibling, while closing immediately on `mouse.exited.global` and `display_change`.

## Verification

- When SketchyBar or SbarLua rendering, event, or serialization semantics are uncertain, inspect the packaged sources directly (`darwinConfigurations.<host>.pkgs.sketchybar.src` and `.pkgs.sbarlua.src`) instead of guessing.
- Build the affected host's Hjem preflight (`just hjem build <host>`) after Lua or option changes so `sketchybar-lua`'s `checkPhase` runs `lua/test.lua`; pure evaluation checks do not guarantee `checkPhase` ran.
- Live rendering—CoreText metrics, notch clearance, blur and opacity, hover transitions, and scrolling feel—cannot be verified on headless or VM hosts without the target display; report it as unverified until checked on the target Mac.
