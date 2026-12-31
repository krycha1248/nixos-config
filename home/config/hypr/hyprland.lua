-- ============================================================
-- Hyprland — Dynamic Matugen (Lua config)
-- ============================================================

-- ---------- Monitors (base fallback) ----------
-- Used until hyprmoncfg applies a saved layout (loaded at the end of this file).

local function find_internal_panel()
    for i = 0, 3 do
        for _, conn in ipairs({ "eDP-1", "eDP-2", "LVDS-1" }) do
            local f = io.open("/sys/class/drm/card" .. i .. "-" .. conn .. "/status", "r")
            if f then
                f:close()
                return conn
            end
        end
    end
    return nil
end

local laptop_panel = find_internal_panel()

-- Internal panel — main display (laptops only)
if laptop_panel then
    hl.monitor({
        output   = laptop_panel,
        mode     = "preferred",
        position = "auto",
        scale    = 1.2,
    })
end

-- Lenovo — optional, independent, positioned to the right
hl.monitor({
    output   = "desc:Lenovo Group Limited T24m-29 V90CA7RF",
    mode     = "1920x1080@75",
    position = "auto-center-right",
    scale    = 1.0,
})

-- Fallback — on laptops mirror internal panel for unknown outputs (e.g. HDMI projector);
-- on desktops use independent auto-positioned outputs.
if laptop_panel then
    hl.monitor({
        output   = "",
        mode     = "preferred",
        position = "auto",
        scale    = 1.0,
        mirror   = laptop_panel,
    })
else
    hl.monitor({
        output   = "",
        mode     = "preferred",
        position = "auto",
        scale    = 1.0,
    })
end

-- Workaround for mirror rendering artifacts: disable damage tracking whenever
-- any monitor is mirroring, and restore default (2) when mirroring ends.
local function sync_mirror_damage_tracking()
    local has_mirror = false
    for _, m in ipairs(hl.get_monitors() or {}) do
        if m.is_mirror then
            has_mirror = true
            break
        end
    end

    hl.config({
        debug = {
            damage_tracking = has_mirror and 0 or 2,
        },
    })
end

hl.on("hyprland.start", sync_mirror_damage_tracking)
hl.on("config.reloaded", sync_mirror_damage_tracking)
hl.on("monitor.added", sync_mirror_damage_tracking)
hl.on("monitor.removed", sync_mirror_damage_tracking)
hl.on("monitor.layout_changed", sync_mirror_damage_tracking)


-- ---------- Environment ----------

hl.env("XCURSOR_THEME", "catppuccin-mocha-dark-cursors")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "catppuccin-mocha-dark-cursors")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("TZDIR", "/etc/zoneinfo")


-- ---------- Plugins ----------
-- Managed declaratively by Home Manager (~/.config/hypr/plugins.lua).

local plugins_file = os.getenv("HOME") .. "/.config/hypr/plugins.lua"
local pf = io.open(plugins_file, "r")
if pf then
    pf:close()
    pcall(dofile, plugins_file)
end

local function is_plugin_loaded(name)
    for _, p in ipairs(hl.get_loaded_plugins() or {}) do
        if p.name == name then
            return true
        end
    end
    return false
end

if is_plugin_loaded("dynamic-cursors") then
    hl.config({
        plugin = {
            dynamic_cursors = {
                enabled = true,
                mode    = "none",

                shake = {
                    enabled   = true,
                    effects   = false,
                    threshold = 4.0,
                    base      = 2.0,
                    speed     = 3.0,
                    influence = 2.5,
                    limit     = 4.5,
                    timeout   = 500,
                },

                hyprcursor = {
                    enabled    = true,
                    nearest    = false,
                    resolution = -1,
                },
            },
        },
    })
end

if is_plugin_loaded("macos-zoom") then
    hl.config({
        cursor = {
            zoom_detached_camera = false,
            zoom_rigid           = false,
        },
        plugin = {
            macos_zoom = {
                raw_scroll           = true,
                modifier             = "SUPER",
                sensitivity          = 0.01,
                consume_scroll       = true,
                step                 = 1.20,
                min_factor           = 1.0,
                max_factor           = 40.0,
                snap_threshold       = 1.05,
                toggle_factor        = 2.0,
                independent_displays = true,
            },
        },
    })
end

if is_plugin_loaded("HyprCapture") then
    hl.config({
        plugin = {
            hyprcapture = {
                default_mode                   = "region",
                fullscreen_scope               = "current",
                overlay_scope                  = "focus",
                window_background              = "follow-system",
                window_border                  = "keep",
                window_shadow                  = "keep",
                notification_backend           = "system",
                screenshot_notification        = true,
                save                           = false,
                clipboard                      = true,
                show_thumbnail                 = false,
                fusion_mode                    = false,
                selection_guides               = false,
                ocr_mode                       = "text_layer",
                ocr_engine                     = "tesseract",
                ocr_languages                  = "pol+eng",
                save_dir                       = "$XDG_PICTURES_DIR/Screenshots",
                record_save_dir                = "$XDG_VIDEOS_DIR/Recordings",
                record_format                  = "mp4",
                record_fps                     = 60,
                record_codec                   = "auto",
                record_audio                   = "system",
                record_audio_output            = "auto",
                record_audio_echo_cancellation = 0,
            },
        },
    })
end


-- ---------- Dynamic Theme (matugen) ----------

local theme = {
    primary         = "89b4fa",
    tertiary        = "f5c2e7",
    outline_variant = "45475a",
}

local matugen_file = os.getenv("HOME") .. "/.cache/matugen/hyprland.lua"
local mf = io.open(matugen_file, "r")
if mf then
    mf:close()
    local ok, loaded = pcall(dofile, matugen_file)
    if ok and type(loaded) == "table"
        and type(loaded.primary) == "string"
        and type(loaded.tertiary) == "string"
        and type(loaded.outline_variant) == "string" then
        theme = loaded
    end
end


-- ---------- General / Layout / Decoration / Input ----------

hl.config({
    general = {
        gaps_in     = 3,
        gaps_out    = 6,
        border_size = 2,

        col = {
            active_border   = { colors = { "rgba(" .. theme.primary .. "ee)", "rgba(" .. theme.tertiary .. "ee)" }, angle = 45 },
            inactive_border = "rgba(" .. theme.outline_variant .. "aa)",
        },

        layout        = "dwindle",
        allow_tearing = false,
    },

    xwayland = {
        force_zero_scaling = true,
    },

    dwindle = {
        preserve_split = true,
    },

    misc = {
        disable_hyprland_logo      = true,
        disable_splash_rendering   = true,
        background_color           = "0x000000",
        mouse_move_enables_dpms    = true,
        key_press_enables_dpms     = true,
        allow_session_lock_restore = true,
    },

    render = {
        cm_enabled = false,
    },

    decoration = {
        rounding = 8,

        blur = {
            enabled           = true,
            size              = 8,
            passes            = 3,
            new_optimizations = true,
        },
    },

    animations = {
        enabled = true,
    },

    input = {
        kb_layout          = "pl",
        follow_mouse       = 1,
        numlock_by_default = true,

        touchpad = {
            natural_scroll = true,
        },
    },
})


-- ---------- Rules ----------

hl.window_rule({
    name    = "xwayland-no-blur",
    match   = { xwayland = true },
    no_blur = true,
})

hl.window_rule({
    name            = "bitwarden-chrome-ext-class",
    match           = { class = "^chrome-nngceckbapebfimnlniiiahkandclblb-.*$" },
    float           = true,
    center          = true,
    persistent_size = true,
})

hl.window_rule({
    name            = "bitwarden-chrome-ext-title",
    match           = { initial_title = "^(.*_crx_nngceckbapebfimnlniiiahkandclblb.*|Extension: \\(Bitwarden.*)$" },
    float           = true,
    center          = true,
    persistent_size = true,
})

hl.window_rule({
    name  = "picture-in-picture",
    match = { title = "^(Picture-in-Picture|Picture in picture)$" },
    float = true,
    pin   = true,
})

hl.window_rule({
    name   = "floating-dialogs",
    match  = { title = "^(Open File|Open Files|Save File|Save As|Select a File|Choose Files).*$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name   = "floating-utilities",
    match  = { class = "^(hyprmoncfg|system-config-printer)$" },
    float  = true,
    center = true,
})

hl.layer_rule({
    name         = "quickshell-modal-blur",
    match        = { namespace = "^quickshell-modal$" },
    blur         = true,
    blur_popups  = true,
    ignore_alpha = 0.1,
    animation    = "fade",
})

hl.layer_rule({
    name         = "quickshell-bar-blur",
    match        = { namespace = "^quickshell-bar$" },
    blur         = true,
    blur_popups  = true,
    ignore_alpha = 0.05,
    no_anim      = true,
})

hl.layer_rule({
    name         = "notifications-blur",
    match        = { namespace = "^quickshell-notifications$" },
    blur         = true,
    blur_popups  = true,
    ignore_alpha = 0.1,
    animation    = "fade",
})

hl.layer_rule({
    name         = "quickshell-panel-blur",
    match        = { namespace = "^quickshell-panel$" },
    blur         = true,
    blur_popups  = true,
    ignore_alpha = 0.1,
    animation    = "fade",
})

hl.layer_rule({
    name         = "quickshell-drawer-blur",
    match        = { namespace = "^quickshell-drawer$" },
    blur         = true,
    blur_popups  = true,
    ignore_alpha = 0.1,
    animation    = "slide right",
})

hl.layer_rule({
    name    = "quickshell-backdrop-no-anim",
    match   = { namespace = "^quickshell-backdrop$" },
    no_anim = true,
})


-- ---------- Animations ----------

hl.curve("macos",      { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
hl.curve("macosOut",   { type = "bezier", points = { { 0.16, 1.0 }, { 0.3,  1.0 } } })
hl.curve("macosInOut", { type = "bezier", points = { { 0.4,  0.0 }, { 0.2,  1.0 } } })

-- Windows
hl.animation({ leaf = "windows",    enabled = true, speed = 6, bezier = "macos" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 6, bezier = "macosOut" })

-- UI
hl.animation({ leaf = "border",        enabled = true, speed = 6, bezier = "macos" })
hl.animation({ leaf = "fade",          enabled = true, speed = 6, bezier = "macosOut" })
hl.animation({ leaf = "layersIn",      enabled = true, speed = 5, bezier = "macos",    style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true, speed = 4, bezier = "macosOut", style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 5, bezier = "macos" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 4, bezier = "macosOut" })

-- Workspaces
hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "macosInOut" })


-- ---------- Devices & Gestures ----------

hl.device({
    name          = "tpps/2-elan-trackpoint",
    sensitivity   = -0.2,
    scroll_factor = 0.5,
})

hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})


-- ---------- Keybinds ----------

local mainMod = "SUPER"

-- Terminal
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd("kitty"))

-- Close window
hl.bind(mainMod .. " + Q", hl.dsp.window.close())

-- Fullscreen
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))

-- Toggle floating
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))

-- Reload config
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("hyprctl reload"))

-- Power menu
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.exec_cmd("qs ipc -p ~/.config/quickshell call shell togglePowerMenu"))

-- Lock Hyprland
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("qs-lock"))

-- App launcher
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd("qs ipc -p ~/.config/quickshell call shell toggleLauncher"))

-- Wallpaper & theme picker
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd("set-wallpaper"))

-- Control Center drawer
hl.bind(mainMod .. " + N", hl.dsp.exec_cmd("qs ipc -p ~/.config/quickshell call shell toggleControlCenter"))

-- Clipboard history popup
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd("qs ipc -p ~/.config/quickshell call shell toggleClipboard"))

-- Window switcher popup
hl.bind("ALT + Tab", hl.dsp.exec_cmd("qs ipc -p ~/.config/quickshell call shell toggleWindows"))

-- Emoji picker popup
hl.bind(mainMod .. " + period", hl.dsp.exec_cmd("qs ipc -p ~/.config/quickshell call shell toggleEmoji"))

-- Shortcuts cheat sheet popup
hl.bind(mainMod .. " + slash",         hl.dsp.exec_cmd("qs ipc -p ~/.config/quickshell call shell toggleShortcuts"))

-- Shortcuts cheat sheet popup
hl.bind(mainMod .. " + SHIFT + slash", hl.dsp.exec_cmd("qs ipc -p ~/.config/quickshell call shell toggleShortcuts"))

-- Color picker (copies hex to clipboard)
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"))

-- Toggle scratchpad
hl.bind(mainMod .. " + grave",         hl.dsp.workspace.toggle_special("magic"))

-- Move window to scratchpad
hl.bind(mainMod .. " + SHIFT + grave", hl.dsp.window.move({ workspace = "special:magic" }))

-- Previous workspace
hl.bind(mainMod .. " + Tab", hl.dsp.focus({ workspace = "previous" }))

-- Toggle split
hl.bind(mainMod .. " + P", hl.dsp.layout("togglesplit"))


-- ---------- Focus ----------

hl.bind(mainMod .. " + Left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + Right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + Up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + Down",  hl.dsp.focus({ direction = "down" }))


-- ---------- Move windows ----------

hl.bind(mainMod .. " + SHIFT + Left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + Right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mainMod .. " + SHIFT + Up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + Down",  hl.dsp.window.move({ direction = "down" }))


-- ---------- Move windows & workspaces across monitors ----------

hl.bind(mainMod .. " + ALT + Left",          hl.dsp.window.move({ monitor = "l" }))
hl.bind(mainMod .. " + ALT + Right",         hl.dsp.window.move({ monitor = "r" }))
hl.bind(mainMod .. " + SHIFT + ALT + Left",  hl.dsp.workspace.move({ monitor = "l" }))
hl.bind(mainMod .. " + SHIFT + ALT + Right", hl.dsp.workspace.move({ monitor = "r" }))


-- ---------- Resize windows ----------

hl.bind(mainMod .. " + CTRL + Left",  hl.dsp.window.resize({ x = -40, y = 0,   relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + Right", hl.dsp.window.resize({ x = 40,  y = 0,   relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + Up",    hl.dsp.window.resize({ x = 0,   y = -40, relative = true }), { repeating = true })
hl.bind(mainMod .. " + CTRL + Down",  hl.dsp.window.resize({ x = 0,   y = 40,  relative = true }), { repeating = true })


-- ---------- Workspaces ----------

for i = 1, 9 do
    hl.bind(mainMod .. " + " .. i,         hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end


-- ---------- Mouse ----------

hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })


-- ---------- Brightness ----------

-- Increase brightness
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("osd-control brightness-up"),   { locked = true, repeating = true })
-- Decrease brightness
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("osd-control brightness-down"), { locked = true, repeating = true })


-- ---------- Audio ----------

-- Volume up
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("osd-control volume-up"),   { locked = true, repeating = true })
-- Volume down
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("osd-control volume-down"), { locked = true, repeating = true })
-- Mute audio
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("osd-control volume-mute"), { locked = true })
-- Mute microphone
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("osd-control mic-mute"),    { locked = true })


-- ---------- Media ----------

-- Play / pause media
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
-- Play / pause media
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
-- Next track
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"),       { locked = true })
-- Previous track
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"),   { locked = true })


-- ---------- Screenshots, OCR & Screen Recording ----------

if hl.plugin.hyprcapture ~= nil then
    -- Screenshot screen (edit)
    hl.bind("Print", function()
        hl.plugin.hyprcapture.open_editor("fullscreen")
    end)
    -- Screenshot window (edit)
    hl.bind("ALT + Print", function()
        hl.plugin.hyprcapture.open_editor("window")
    end)
    -- Screenshot region (edit)
    hl.bind(mainMod .. " + SHIFT + S", function()
        hl.plugin.hyprcapture.open_editor("region")
    end)
    -- Record region (toggle)
    hl.bind(mainMod .. " + R", function()
        hl.plugin.hyprcapture.record_toggle("region")
    end)
    -- Record screen (toggle)
    hl.bind(mainMod .. " + ALT + R", function()
        hl.plugin.hyprcapture.record_toggle("fullscreen")
    end)
end

-- OCR region to clipboard
hl.bind(mainMod .. " + SHIFT + O", hl.dsp.exec_cmd("ocr-screenshot"))


-- ---------- Dynamic Monitors (hyprmoncfg) ----------
-- Loaded last so saved hyprmoncfg profiles override the fallback rules above.

local hyprmoncfg_monitors = os.getenv("HOME") .. "/.config/hypr/hyprmoncfg-monitors.lua"
local f = io.open(hyprmoncfg_monitors, "r")
if f then
    f:close()
    pcall(dofile, hyprmoncfg_monitors)
end
