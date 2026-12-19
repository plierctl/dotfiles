-- Hyprland 0.57 • desktop
local terminal = "kitty"
local browser = "firefox"
local files = "dolphin"
local launcher = "rofi -show drun -modes drun,filebrowser,run,window"
local music = "psysonic"

-- Follow the display's preferred mode on any connector.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1, vrr = 1 })

hl.env("HYPRCURSOR_THEME", "rose-pine-hyprcursor")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XCURSOR_SIZE", "24")

-- The two border colors are from the old Wallust palette.
local active, inactive = "rgb(75745E)", "rgb(312E1B)"
hl.config({
    general = {
        layout = "dwindle", resize_on_border = true,
        border_size = 3, gaps_in = 4, gaps_out = 6,
        col = { active_border = active, inactive_border = inactive },
    },
    dwindle = { preserve_split = true, special_scale_factor = 0.8 },
    master = { orientation = "center" },
    decoration = {
        rounding = 10, inactive_opacity = 0.9, dim_special = 0.8,
        shadow = { range = 3, render_power = 1, color = active, color_inactive = inactive },
        blur = { size = 6, passes = 2, special = true, popups = true },
    },
    input = {
        kb_layout = "us", numlock_by_default = true,
        repeat_rate = 50, repeat_delay = 300,
        follow_mouse = 2, float_switch_override_focus = 0,
        touchpad = { natural_scroll = true, middle_button_emulation = true },
    },
    binds = { workspace_back_and_forth = 1, allow_workspace_cycles = true },
    cursor = { no_warps = true, warp_on_change_workspace = 2 },
    misc = {
        middle_click_paste = false, mouse_move_enables_dpms = true,
        initial_workspace_tracking = 0, disable_hyprland_logo = true,
        disable_splash_rendering = true,
    },
})

hl.curve("quick", { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } })
hl.animation({ leaf = "windows", enabled = true, speed = 3, bezier = "quick", style = "popin 60%" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.5, bezier = "quick" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "quick", style = "slide" })

-- Run once per session. Remove any service already managed by your session manager.
hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user start hyprpolkitagent.service")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("waybar")
    hl.exec_cmd("swaync")
    hl.exec_cmd("if command -v nm-applet >/dev/null; then exec nm-applet --indicator; fi")
    hl.exec_cmd("if command -v awww-daemon >/dev/null; then exec awww-daemon; else exec swww-daemon --format xrgb; fi")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)

local bind, dsp = hl.bind, hl.dsp
local win, run = dsp.window, dsp.exec_cmd

-- Applications. A single tiled terminal fills the available workspace.
bind("SUPER + Return", run(terminal))
bind("SUPER + SHIFT + Return", run(terminal, {
    float = true, size = { "monitor_w * 0.70", "monitor_h * 0.60" },
    move = { "monitor_w * 0.15", "monitor_h * 0.05" },
}))
bind("SUPER + D", run(launcher))
bind("SUPER + B", run(browser))
bind("SUPER + E", run(files))
bind("SUPER + C", run("qalculate-gtk", { float = true, center = true }))
bind("SUPER + Tab", run("rofi -show window"))
bind("SUPER + N", run("swaync-client -t -sw"))
bind("CTRL + SHIFT + Escape", run(terminal .. " -e btop", { float = true, center = true }))

-- The picker only sees previews. Decode the original bytes after selection.
bind("SUPER + V", run([[
    item=$(cliphist list | rofi -config "$HOME/.config/rofi/config-clipboard.rasi" -dmenu -no-custom -i -p Clipboard -display-columns 2 \
        -kb-custom-1 Control+Delete -kb-custom-2 Alt+Delete)
    case $? in
        0)  [ -n "$item" ] && printf '%s\n' "$item" | cliphist decode | wl-copy ;;
        10) [ -n "$item" ] && printf '%s\n' "$item" | cliphist delete ;;
        11) answer=$(printf 'Cancel\nClear history\n' | rofi -config "$HOME/.config/rofi/config-clipboard.rasi" -dmenu -no-custom -p "Clear all?") &&
            [ "$answer" = "Clear history" ] && cliphist wipe ;;
    esac
]]))

-- Super + M toggles the music workspace independently of Super + U.
-- Launch Psysonic only when Hyprland creates an empty music workspace.
bind("SUPER + M", dsp.workspace.toggle_special("music"))
hl.on("workspace.created", function(ws)
    if ws.addressable_name == "special:music" and ws.is_empty then
        hl.exec_cmd(music, { workspace = ws.addressable_name .. " silent" })
    end
end)

-- Windows
bind("SUPER + Q", win.close())
bind("SUPER + F", win.fullscreen({ mode = "maximized" }))
bind("SUPER + SHIFT + F", win.fullscreen({ mode = "fullscreen" }))
bind("SUPER + Space", win.float({ action = "toggle" }))
bind("SUPER + S", dsp.layout("togglesplit"))
bind("SUPER + P", function()
    local current = hl.get_config("general.layout")
    hl.config({ general = { layout = current == "dwindle" and "master" or "dwindle" } })
end)
bind("ALT + Tab", function()
    hl.dispatch(win.cycle_next())
    hl.dispatch(win.alter_zorder({ mode = "top" }))
end)
bind("SUPER + mouse:272", win.drag(), { mouse = true })
bind("SUPER + mouse:273", win.resize(), { mouse = true })

-- Vim directions. Resize by 50 pixels per key repeat.
local directions = {
    H = { "left", -50, 0 }, J = { "down", 0, 50 },
    K = { "up", 0, -50 },   L = { "right", 50, 0 },
}
for key, values in pairs(directions) do
    local direction, dx, dy = table.unpack(values)
    bind("SUPER + " .. key, dsp.focus({ direction = direction }))
    bind("SUPER + CTRL + " .. key, win.move({ direction = direction }))
    bind("SUPER + ALT + " .. key, win.swap({ direction = direction }))
    bind("SUPER + SHIFT + " .. key, win.resize({ x = dx, y = dy, relative = true }), { repeating = true })
end

-- Physical number row, 1 through 0. Shift follows the window. Ctrl stays put.
for i = 1, 10 do
    local key = "code:" .. (9 + i)
    bind("SUPER + " .. key, dsp.focus({ workspace = i }))
    bind("SUPER + SHIFT + " .. key, win.move({ workspace = i, follow = true }))
    bind("SUPER + CTRL + " .. key, win.move({ workspace = i, follow = false }))
end
bind("SUPER + Left", dsp.focus({ workspace = "m-1" }))
bind("SUPER + Right", dsp.focus({ workspace = "m+1" }))
bind("SUPER + U", dsp.workspace.toggle_special("scratch"))
bind("SUPER + SHIFT + U", win.move({ workspace = "special:scratch", follow = true }))

-- Session
bind("SUPER + Escape", run([[pidof hyprlock || python3 "$HOME/.config/hypr/scripts/lock.py" || hyprlock]]))
bind("CTRL + ALT + Delete", run("wlogout"))
bind("XF86Sleep", run("systemctl suspend"), { locked = true })

-- Screenshots save a PNG and copy it. Cancelling slurp leaves the clipboard alone.
local function shot(command)
    return run([[
        dir="$HOME/Pictures/Screenshots"
        mkdir -p "$dir" || exit 1
        file="$dir/$(date +%Y-%m-%d_%H-%M-%S-%N).png"
    ]] .. command .. [[ "$file" && wl-copy --type image/png < "$file"]])
end
bind("SUPER + Print", shot("grim"))
bind("SUPER + SHIFT + Print", shot('area=$(slurp) && grim -g "$area"'))
bind("ALT + Print", shot([[
    area=$(hyprctl -j activewindow | jq -er 'select(.at and .size) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"') &&
    grim -g "$area"]]))
bind("SUPER + SHIFT + S", run('area=$(slurp) && grim -g "$area" - | swappy -f -'))

-- Volume and mute
local louder = "wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+"
local quieter = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"
bind("SUPER + mouse_down", run(louder), { locked = true })
bind("SUPER + mouse_up", run(quieter), { locked = true })
bind("XF86AudioRaiseVolume", run(louder), { locked = true, repeating = true })
bind("XF86AudioLowerVolume", run(quieter), { locked = true, repeating = true })
bind("XF86AudioMute", run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
bind("XF86AudioMicMute", run("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
