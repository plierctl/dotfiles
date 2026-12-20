#!/usr/bin/env bash
#
# Dotfiles installer for an Arch Linux Hyprland desktop.
#
#   ./install.sh            Install packages, then link the configs
#   ./install.sh packages   Install packages only (uses sudo)
#   ./install.sh link       Link configs into ~/.config and start the weather timer
#   ./install.sh unlink     Remove the links and stop the weather timer
#   ./install.sh sddm       Optional login screen theme (see sddm/install.sh)
#
# Linking moves anything already at ~/.config/<app> to ~/.config/<app>.bak-<date>,
# so nothing is deleted. To go back: ./install.sh unlink, then rename the .bak folder.

set -euo pipefail

# --- Settings: edit these lists to change what gets installed or linked -------

# The repo folder, wherever it was cloned.
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Folders in config/ that get linked to ~/.config/<name>.
apps=(hypr kitty rofi waybar)

# Systemd user units in systemd/user/ that refresh the lock screen weather.
units=(hyprlock-weather.service hyprlock-weather.timer)

# Required: the desktop does not work without these (official Arch repos).
required_packages=(
    # Used by this script and the weather timer
    git stow python
    # The desktop itself and what it starts at login
    hyprland hyprlock hypridle hyprpolkitagent
    kitty rofi waybar swaync swww wl-clipboard cliphist wireplumber libnotify
    # Fonts used by the themes
    ttf-jetbrains-mono ttf-jetbrains-mono-nerd ttf-fantasque-nerd
    ttf-victor-mono-nerd otf-font-awesome noto-fonts-emoji
)

# Optional: apps opened by shortcuts and Waybar clicks. You are asked first.
optional_packages=(
    firefox dolphin qalculate-gtk             # browser, files, calculator
    grim slurp swappy jq                      # screenshots (jq finds the active window)
    pavucontrol network-manager-applet        # audio and network settings
    btop nvtop                                # system monitors
)

# Optional AUR packages. Installed with paru or yay if one is present.
optional_aur_packages=(wlogout psysonic rose-pine-hyprcursor)

# Lock screen wallpaper. Kept outside the repo because it is a personal image.
lock_wallpaper=$HOME/.local/share/hyprlock/wallpaper.jpg
old_wallpaper=$HOME/.config/hypr/wallpaper_effects/.wallpaper_current

# --- Helpers ------------------------------------------------------------------

say() { printf '==> %s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# True if $1 is a symlink that points into this repo (i.e. we created it).
is_our_link() { [[ -L $1 && $(readlink -f "$1") == "$repo"/* ]]; }

# --- Steps --------------------------------------------------------------------

install_packages() {
    say "Installing required packages"
    sudo pacman -S --needed "${required_packages[@]}"

    local answer
    read -rp "==> Install optional apps too (${optional_packages[*]})? [y/N] " answer
    if [[ $answer == [yY]* ]]; then
        sudo pacman -S --needed "${optional_packages[@]}"
    fi

    # AUR packages need a helper; use whichever one is installed.
    local helper
    for helper in paru yay; do
        if command -v "$helper" >/dev/null; then
            read -rp "==> Install AUR extras with $helper (${optional_aur_packages[*]})? [y/N] " answer
            if [[ $answer == [yY]* ]]; then
                "$helper" -S --needed "${optional_aur_packages[@]}"
            fi
            return
        fi
    done
    say "No AUR helper found. Optional AUR extras: ${optional_aur_packages[*]}"
}

link_configs() {
    command -v stow >/dev/null || die "stow is not installed. Run: ./install.sh packages"
    mkdir -p "$HOME/.config"

    # Save the old lock wallpaper before its folder gets moved aside below.
    if [[ -s $old_wallpaper && ! -e $lock_wallpaper ]]; then
        say "Copying your current wallpaper to $lock_wallpaper"
        install -Dm600 "$old_wallpaper" "$lock_wallpaper"
    fi

    # Move existing configs out of the way so Stow can link the whole folder.
    local app target stamp
    stamp=$(date +%Y%m%d-%H%M%S)
    for app in "${apps[@]}"; do
        target=$HOME/.config/$app
        if is_our_link "$target"; then
            say "Already linked: $target"
        elif [[ -e $target || -L $target ]]; then
            say "Backing up $target -> $target.bak-$stamp"
            mv "$target" "$target.bak-$stamp"
        fi
    done

    # Stow creates ~/.config/<app> -> <repo>/config/<app> for each folder.
    # --restow makes it safe to run again after pulling changes.
    say "Linking configs into ~/.config"
    stow --dir="$repo" --target="$HOME/.config" --restow config

    # Link the weather units and start the timer.
    local unit_dir=$HOME/.config/systemd/user unit
    mkdir -p "$unit_dir"
    for unit in "${units[@]}"; do
        ln -sfn "$repo/systemd/user/$unit" "$unit_dir/$unit"
    done
    systemctl --user daemon-reload
    systemctl --user enable --now hyprlock-weather.timer

    say "Done. Sign out and back in to load the new desktop."
}

unlink_configs() {
    # Stop the weather timer and remove its unit links.
    local unit_dir=$HOME/.config/systemd/user unit
    systemctl --user disable --now hyprlock-weather.timer || true
    for unit in "${units[@]}"; do
        if is_our_link "$unit_dir/$unit"; then rm "$unit_dir/$unit"; fi
    done
    systemctl --user daemon-reload

    say "Removing config links"
    stow --dir="$repo" --target="$HOME/.config" --delete config

    # Point the user at any backups they may want back.
    local backups=("$HOME"/.config/*.bak-*)
    if [[ -e ${backups[0]} ]]; then
        say "Backups you can rename back into place:"
        printf '    %s\n' "${backups[@]}"
    fi
}

# --- Main ---------------------------------------------------------------------

[[ $EUID != 0 ]] || die "Run as your normal user, not root. The script uses sudo when needed."

case ${1:-all} in
    all)      install_packages; link_configs ;;
    packages) install_packages ;;
    link)     link_configs ;;
    unlink)   unlink_configs ;;
    sddm)     exec bash "$repo/sddm/install.sh" ;;
    *)        sed -n '3,12p' "$0"; exit 1 ;;   # print the usage block at the top
esac
