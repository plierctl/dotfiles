#!/usr/bin/env bash
# Real GNU Stow, disposable desktop files, no live compositor, systemd or sudo.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/test home"
export XDG_CONFIG_HOME="$HOME/.config"
export PATH="$HOME/bin:$PATH"
base=$XDG_CONFIG_HOME
repo="$tmp/test checkout"
mkdir -p "$repo" "$HOME/bin" "$base"/{kitty,waybar,swaync} "$HOME/old"/wallpaper_effects
cp -R install.sh config systemd "$repo"
ln -s "$HOME/old" "$base/hypr"
echo wallpaper > "$HOME/old/wallpaper_effects/.wallpaper_current"
echo local > "$base/kitty/preserve"
echo untouched > "$base/swaync/config.json"
cat > "$HOME/bin/Hyprland" <<'EOF'
#!/usr/bin/env bash
[[ $1 == --verify-config && $2 == -c && -r $3 ]]
EOF
cat > "$HOME/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$HOME/units.log"
[[ $1 == --user ]] || exit 11
if [[ $2 == enable && -e $HOME/fail ]]; then exit 3; fi
EOF
ln -s /usr/bin/true "$HOME/bin/hypridle"
ln -s /usr/bin/true "$HOME/bin/hyprlock"
chmod +x "$HOME/bin/"{systemctl,Hyprland}
run() { "$repo/install.sh" "$@" > "$HOME/output"; }
original() {
    [[ ! -L $base/kitty && $(cat "$base/kitty/preserve") == local ]]
    [[ ! -e $base/rofi && -d $base/waybar && ! -L $base/waybar ]]
    [[ $(readlink "$base/hypr") == "$HOME/old" ]]
    [[ $(cat "$base/swaync/config.json") == untouched ]]
    [[ ! -L $base/systemd/user/hyprlock-weather.timer ]]
}
run --check
original
run --apply
for app in hypr kitty rofi waybar; do
    [[ -L $base/$app && $base/$app -ef $repo/config/$app ]]
done
echo 'added config' > "$base/hypr/extra.lua"
[[ -f $repo/config/hypr/extra.lua ]]
[[ -L $base/systemd/user/hyprlock-weather.timer ]]
[[ -L $base/systemd/user/hyprlock-weather.service ]]
grep -qx -- '--user enable --now hyprlock-weather.timer' "$HOME/units.log"
cmp "$HOME/old/wallpaper_effects/.wallpaper_current" "$HOME/.local/share/hyprlock/wallpaper.jpg"
run --apply
backups=("$base"/desktop-backup.*)
[[ ${#backups[@]} == 1 ]]
run --restore "${backups[0]}"
original
touch "$HOME/fail"
if run --apply 2>"$HOME/failed"; then exit 1; fi
grep -q 'Setup interrupted' "$HOME/failed"
original
rm "$HOME/fail"
echo unrelated > "$base/systemd/user/hyprlock-weather.service"
if run --apply 2>"$HOME/failed"; then exit 1; fi
grep -q 'Conflicting' "$HOME/failed"
[[ $(cat "$base/systemd/user/hyprlock-weather.service") == unrelated ]]
original
echo 'Stow links, independent weather units, backup, restore and rollback verified.'
