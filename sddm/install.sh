#!/usr/bin/env bash
#
# Optional login screen: installs the Sugar Candy SDDM theme system-wide.
# Run it through ./install.sh sddm as your normal user; it uses sudo where needed.
#
# Steps:
#   1. Install SDDM and the Qt 5 libraries the theme needs.
#   2. Fetch the theme (a Git submodule pinned to one upstream commit).
#   3. Copy it to /usr/share/sddm/themes, with a fix so it fits every display.
#   4. Select it with a drop-in file in /etc/sddm.conf.d.
#
# The background is your desktop wallpaper, if ./install.sh wallpaper set one.
#
# Nothing is restarted. The theme shows up the next time SDDM starts.
# To undo the selection:  sudo rm /etc/sddm.conf.d/90-dotfiles-sugar-candy.conf

set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo"

theme_name=sugar-candy-dotfiles
theme_dir=/usr/share/sddm/themes/$theme_name
dropin_name=90-dotfiles-sugar-candy.conf
submodule=vendor/sugar-candy
wallpaper=$HOME/.local/share/hyprlock/wallpaper.jpg   # same file as install.sh

# Sugar Candy is a Qt 5 theme.
packages=(sddm qt5-declarative qt5-quickcontrols2 qt5-graphicaleffects qt5-svg noto-fonts)

say() { printf '==> %s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[[ $EUID != 0 ]] || die "Run as your normal user, not root."

# 1. Packages
say "Installing SDDM and Qt 5 packages"
# The on-screen keyboard is optional and may leave the repos, so only add it if it exists.
if pacman -Si qt5-virtualkeyboard >/dev/null 2>&1; then packages+=(qt5-virtualkeyboard); fi
sudo pacman -S --needed "${packages[@]}"

# 2. Fetch the theme. Framagit sometimes rate-limits Git, so fall back to the
#    GitHub mirror. The submodule pins the commit, so both give the same files.
say "Fetching the Sugar Candy theme"
if ! git submodule update --init -- "$submodule"; then
    say "Framagit failed, trying the GitHub mirror"
    git -c url.https://github.com/zvolin/sddm-sugar-candy.git.insteadOf=https://framagit.org/MarianArlt/sddm-sugar-candy.git \
        submodule update --init -- "$submodule"
fi

# 3. Build the theme in a temp folder. "git archive" exports only committed
#    files, so no .git folder or stray local edits end up in the system copy.
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
git -C "$submodule" archive HEAD | tar -x -C "$tmp"

# Upstream hard-codes the screen size, which breaks on multiple displays.
# Deleting these two lines lets SDDM size the greeter to each screen.
fixed_size='config\.Screen\(Height || Screen\.height\|Width || Screen\.ScreenWidth\)$'
grep -q "$fixed_size" "$tmp/Main.qml" || die "Main.qml changed upstream; the screen-size fix needs updating."
sed -i "/$fixed_size/d" "$tmp/Main.qml"

# Our settings (12-hour clock) override the theme's defaults.
cp sddm/theme.conf.user "$tmp/theme.conf.user"

# Use the desktop wallpaper. SDDM cannot read your home folder, so copy it in.
# ./install.sh wallpaper makes the same change when the wallpaper changes.
if [[ -s $wallpaper ]]; then
    say "Using your wallpaper as the background"
    install -Dm644 "$wallpaper" "$tmp/Backgrounds/dotfiles.jpg"
    sed -i '/^Background=/d; /^\[General\]/a Background="Backgrounds/dotfiles.jpg"' "$tmp/theme.conf.user"
fi

say "Installing the theme to $theme_dir"
sudo rm -rf -- "$theme_dir"
sudo mkdir -p "$theme_dir"
sudo cp -r "$tmp/." "$theme_dir"
sudo chmod -R u=rwX,go=rX "$theme_dir"

# 4. Select the theme. Settings in /etc/sddm.conf win over this drop-in.
say "Selecting the theme"
sudo install -Dm644 "sddm/$dropin_name" "/etc/sddm.conf.d/$dropin_name"
if grep -qs '^Current=' /etc/sddm.conf; then
    say "Warning: /etc/sddm.conf also sets Current=, which overrides this theme."
fi

say "Done. Preview with:  sddm-greeter --test-mode --theme $theme_dir"
