#!/usr/bin/env bash
# Tests install.sh link/unlink in a throwaway home folder.
# Uses real GNU Stow; systemctl and gsettings are stubs that log their arguments.
set -euo pipefail
cd "$(dirname "$0")/.."

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
export PATH="$HOME/bin:$PATH"
repo="$tmp/repo with spaces"
cfg=$HOME/.config

# A copy of the repo, and an existing desktop setup to be backed up.
mkdir -p "$repo" "$HOME/bin" "$cfg/kitty" "$cfg/hypr/wallpaper_effects"
cp -R install.sh config systemd zsh "$repo"
echo mine > "$cfg/kitty/kitty.conf"
echo myzsh > "$HOME/.zshrc"
echo wallpaper > "$cfg/hypr/wallpaper_effects/.wallpaper_current"
# shellcheck disable=SC2016  # $* and $HOME expand when the stub runs
printf '#!/bin/sh\necho "$*" >> "$HOME/systemctl.log"\n' > "$HOME/bin/systemctl"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "$*" >> "$HOME/gsettings.log"\n' > "$HOME/bin/gsettings"
chmod +x "$HOME/bin/systemctl" "$HOME/bin/gsettings"
# git clone only creates the target folder. chsh logs. getent reports bash as the shell.
# shellcheck disable=SC2016
printf '#!/bin/sh\nfor last; do :; done\nmkdir -p "$last"\necho "$*" >> "$HOME/git.log"\n' > "$HOME/bin/git"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "$*" >> "$HOME/chsh.log"\n' > "$HOME/bin/chsh"
printf '#!/bin/sh\necho "me:x:1000:1000::/home/me:/bin/bash"\n' > "$HOME/bin/getent"
chmod +x "$HOME/bin/git" "$HOME/bin/chsh" "$HOME/bin/getent"

# link: old configs backed up, new ones linked, wallpaper kept, timer enabled, dark mode set.
"$repo/install.sh" link > /dev/null
for app in hypr kitty rofi waybar wlogout; do
    [[ -L $cfg/$app && $cfg/$app -ef $repo/config/$app ]]
done
[[ $(cat "$cfg"/kitty.bak-*/kitty.conf) == mine ]]
[[ $(cat "$HOME/.local/share/hyprlock/wallpaper.jpg") == wallpaper ]]
[[ -L $cfg/systemd/user/hyprlock-weather.timer ]]
grep -qx -- '--user enable --now hyprlock-weather.timer' "$HOME/systemctl.log"
grep -qx 'set org.gnome.desktop.interface color-scheme prefer-dark' "$HOME/gsettings.log"
grep -qx 'set org.gnome.desktop.interface gtk-theme adw-gtk3-dark' "$HOME/gsettings.log"

# link again: nothing new backed up.
"$repo/install.sh" link > /dev/null
backups=("$cfg"/*.bak-*)
[[ ${#backups[@]} == 2 ]]

# shell: Oh My Zsh and its custom plugins cloned, old ~/.zshrc kept, zsh set as login shell.
"$repo/install.sh" shell > /dev/null
[[ -d $HOME/.oh-my-zsh/custom/plugins/zsh-ssh ]]
[[ $(grep -c clone "$HOME/git.log") == 2 ]]
[[ -L $HOME/.zshrc && $HOME/.zshrc -ef $repo/zsh/.zshrc ]]
[[ $(cat "$HOME"/.zshrc.bak-*) == myzsh ]]
grep -qx -- "-s $(command -v zsh)" "$HOME/chsh.log"

# shell again: nothing cloned or backed up twice.
"$repo/install.sh" shell > /dev/null
[[ $(grep -c clone "$HOME/git.log") == 2 ]]
zsh_backups=("$HOME"/.zshrc.bak-*)
[[ ${#zsh_backups[@]} == 1 ]]

# wallpaper: a JPEG is copied for the lock screen and handed to awww.
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "$*" >> "$HOME/awww.log"\n' > "$HOME/bin/awww"
chmod +x "$HOME/bin/awww"
printf '\377\330\377\340 not a real photo' > "$tmp/wall.jpg"
"$repo/install.sh" wallpaper "$tmp/wall.jpg" > /dev/null
cmp -s "$tmp/wall.jpg" "$HOME/.local/share/hyprlock/wallpaper.jpg"
grep -qx -- "img $HOME/.local/share/hyprlock/wallpaper.jpg" "$HOME/awww.log"

# unlink: links gone, backups untouched.
"$repo/install.sh" unlink > /dev/null
for app in hypr kitty rofi waybar wlogout; do [[ ! -e $cfg/$app ]]; done
[[ ! -e $cfg/systemd/user/hyprlock-weather.timer ]]
[[ ! -e $HOME/.zshrc && -d $HOME/.oh-my-zsh ]]
[[ $(cat "$cfg"/kitty.bak-*/kitty.conf) == mine ]]

echo 'link, relink, shell and unlink verified.'
