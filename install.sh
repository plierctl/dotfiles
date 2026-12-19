#!/usr/bin/env bash
# Run as the desktop user. Only the separate --sddm action uses sudo.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
cd "$root"
base=$HOME/.config
unitdir=$base/systemd/user
units=(hyprlock-weather.service hyprlock-weather.timer)
apps=(hypr kitty rofi waybar)
wall=$HOME/.local/share/hyprlock/wallpaper.jpg
oldwall=$base/hypr/wallpaper_effects/.wallpaper_current
action=${1:---check}
die() { printf '%s\n' "$*" >&2; exit 1; }
exists() { [[ -e $1 || -L $1 ]]; }
ours() { [[ -L $1 && $1 -ef $2 ]]; }
usage() {
    echo 'Usage: ./install.sh [--check | --apply [--wallpaper FILE] | --restore BACKUP | --sddm]'
}

[[ $EUID != 0 ]] || die 'Run as your desktop user, without sudo.'
case $action in
    --help|-h) usage; exit ;;
    --sddm) [[ $# == 1 ]] || die 'Run --sddm separately.'; exec bash "$root/sddm/install.sh" ;;
    --check) [[ $# -le 1 ]] || die 'Check takes no options.' ;;
    --apply) [[ $# == 1 || ($# == 3 && $2 == --wallpaper) ]] || { usage; exit 1; } ;;
    --restore) [[ $# == 2 ]] || die 'Supply the backup directory printed by --apply.' ;;
    *) usage; exit 1 ;;
esac
[[ ${XDG_CONFIG_HOME:-$base} == "$base" ]] || die 'This setup uses ~/.config.'
[[ $root != "$base" && $root != "$base/"* ]] || die 'Keep the repo outside ~/.config.'

if [[ $action == --restore ]]; then
    backup=${2%/}
    [[ $backup == "$base"/desktop-backup.* && -f $backup/.source &&
       $(cat "$backup/.source") == "$root" && ! -e $backup/.restored ]] || die 'Wrong or used backup.'
    for app in "${apps[@]}"; do
        ours "$base/$app" "$root/config/$app" || die "Changed path, keeping $base/$app"
        exists "$backup/$app" || [[ -f $backup/.absent-$app ]] || die "Missing backup for $app"
    done
    for unit in "${units[@]}"; do
        ours "$unitdir/$unit" "$root/systemd/user/$unit" || die "Changed user unit $unit"
    done
    systemctl --user disable --now hyprlock-weather.timer
    systemctl --user stop hyprlock-weather.service
    for unit in "${units[@]}"; do
        if ours "$unitdir/$unit" "$root/systemd/user/$unit"; then unlink "$unitdir/$unit"; fi
    done
    systemctl --user daemon-reload
    for app in "${apps[@]}"; do
        unlink "$base/$app"
        if exists "$backup/$app"; then mv -T -- "$backup/$app" "$base/$app"; fi
    done
    touch "$backup/.restored"
    echo 'Previous desktop links and directories restored. Sign in again.'
    exit
fi

# The single Stow package must only contain the four selected directories.
shopt -s nullglob dotglob
for path in "$root"/config/*; do
    case ${path##*/} in hypr|kitty|rofi|waybar) ;; *) die "Unexpected Stow target $path" ;; esac
done
shopt -u nullglob dotglob
for f in hypr/{hyprland.lua,hypridle.conf,hyprlock.conf,scripts/lock.py,scripts/weather.py,wallust/wallust-hyprland.conf} \
         waybar/{config,style.css} rofi/{config.rasi,config-clipboard.rasi,0-shared-fonts.rasi,themes/KooL_style-4.rasi,wallust/colors-rofi.rasi} \
         kitty/{kitty.conf,kitty-themes/00-Default.conf}; do
    [[ -f config/$f ]] || die "Missing config/$f"
done
linked=0
for app in "${apps[@]}"; do
    path=$base/$app
    if ours "$path" "$root/config/$app"; then
        linked=$((linked+1))
        echo "Already linked  $path"
    elif exists "$path"; then
        [[ "$root/" != "$(realpath -m -- "$path")/"* ]] || die "Move this repo outside $path."
        echo "Back up         $path"
    else
        echo "Create link     $path"
    fi
done
[[ $linked == 0 || $linked == 4 ]] || die 'Mixed links. Restore the previous setup before applying.'
for unit in "${units[@]}"; do
    [[ -f systemd/user/$unit ]] || die "Missing $unit"
    if exists "$unitdir/$unit"; then
        ours "$unitdir/$unit" "$root/systemd/user/$unit" || die "Conflicting $unitdir/$unit"
        [[ $linked == 4 ]] || die "Existing weather unit without matching desktop links."
    fi
done
if [[ $# == 3 ]]; then
    # Resolve relative paths against the caller's working directory.
    oldwall=$3
    if [[ $oldwall != /* ]]; then oldwall=$OLDPWD/$oldwall; fi
    [[ -f $oldwall && -r $oldwall ]] || die 'Cannot read the supplied wallpaper.'
    if exists "$wall" && ! cmp -s -- "$oldwall" "$wall"; then
        die "Keeping existing $wall. Back it up before changing wallpapers."
    fi
fi
if [[ ! -s $wall && ! -s $oldwall ]]; then
    echo 'No local lock wallpaper found. The saved dark background color will be used.'
fi
for cmd in stow jq python3 systemctl Hyprland hyprlock hypridle; do
    command -v "$cmd" >/dev/null || die "Missing $cmd. See the Arch dependencies in README.md."
done
Hyprland --verify-config -c "$root/config/hypr/hyprland.lua"
jq -e 'has("hyprland/workspaces") and has("pulseaudio")' config/waybar/config >/dev/null
for cmd in kitty rofi waybar swaync swaync-client wl-paste wl-copy cliphist wpctl nmtui btop nvtop \
           pavucontrol psysonic grim slurp swappy firefox dolphin qalculate-gtk wlogout notify-send pidof; do
    command -v "$cmd" >/dev/null || echo "Optional command missing  $cmd"
done
if [[ $action == --check ]]; then echo 'Check finished. No configuration changed.'; exit; fi

systemctl --user show-environment >/dev/null || die 'Sign into your own systemd user session first.'
mkdir -p "$base" "$unitdir"
if [[ -s $oldwall ]] && ! exists "$wall"; then
    install -Dm600 -- "$oldwall" "$wall"
fi
backup=
changed=()
added=()
rollback() {
    local app unit
    set +e
    if (( ${#added[@]} )); then
        systemctl --user disable --now hyprlock-weather.timer
        systemctl --user stop hyprlock-weather.service
        for unit in "${added[@]}"; do
            if ours "$unitdir/$unit" "$root/systemd/user/$unit"; then unlink "$unitdir/$unit"; fi
        done
        systemctl --user daemon-reload
    fi
    for app in "${changed[@]}"; do
        if ours "$base/$app" "$root/config/$app"; then unlink "$base/$app"; fi
        if exists "$backup/$app" && ! exists "$base/$app"; then
            mv -T -- "$backup/$app" "$base/$app"
        fi
    done
    echo "Setup interrupted. Check backup ${backup:-if present}." >&2
}
trap rollback EXIT
if [[ $linked == 0 ]]; then
    backup=$(mktemp -d "$base/desktop-backup.XXXXXXXX")
    printf '%s\n' "$root" > "$backup/.source"
    printf 'Backup  %s\n' "$backup"
    for app in "${apps[@]}"; do
        changed+=("$app")
        if exists "$base/$app"; then
            mv -T -- "$base/$app" "$backup/$app"
        else
            touch "$backup/.absent-$app"
        fi
    done
    stow --dir="$root" --target="$base" config
    for app in "${apps[@]}"; do
        ours "$base/$app" "$root/config/$app" || die "Stow did not link $app as a directory."
    done
fi
for unit in "${units[@]}"; do
    if ! exists "$unitdir/$unit"; then
        ln -sT -- "$root/systemd/user/$unit" "$unitdir/$unit"
        added+=("$unit")
    fi
done
systemctl --user daemon-reload
systemctl --user enable --now hyprlock-weather.timer
trap - EXIT
echo 'User configs linked and weather timer enabled. Sign in again for startup hooks.'
if [[ -n $backup ]]; then printf 'Restore with  %q --restore %q\n' "$root/install.sh" "$backup"; fi
echo 'For the optional system-wide Sugar Candy greeter run ./install.sh --sddm separately.'
