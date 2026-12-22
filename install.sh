#!/usr/bin/env bash
#
# Dotfiles installer for an Arch Linux Hyprland desktop.
#
#   ./install.sh            Run packages, link and shell
#   ./install.sh packages   Install packages only (uses sudo)
#   ./install.sh link       Link configs into ~/.config, start the weather timer, set dark mode
#   ./install.sh shell      Install Oh My Zsh, link ~/.zshrc and make zsh your login shell
#   ./install.sh unlink     Remove the links and stop the weather timer
#   ./install.sh sddm       Optional login screen theme (see sddm/install.sh)
#   ./install.sh wallpaper <image>
#                           Use one image for the desktop, lock screen and login screen
#
# Linking moves anything already at ~/.config/<app> or ~/.zshrc to <name>.bak-<date>,
# so nothing is deleted. To go back: ./install.sh unlink, then rename the .bak files.

set -euo pipefail

# --- Settings: edit these lists to change what gets installed or linked -------

# The repo folder, wherever it was cloned.
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Folders in config/ that get linked to ~/.config/<name>.
apps=(hypr kitty rofi waybar wlogout)

# Systemd user units in systemd/user/ that refresh the lock screen weather.
units=(hyprlock-weather.service hyprlock-weather.timer)

# Oh My Zsh and the custom plugins zsh/.zshrc uses. They are cloned, not vendored,
# so Oh My Zsh can keep updating itself.
omz_dir=$HOME/.oh-my-zsh
omz_url=https://github.com/ohmyzsh/ohmyzsh.git
omz_custom_plugins=(
    https://github.com/sunlei/zsh-ssh.git
)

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
    # Dark mode: a dark GTK 3 theme, and the portal browsers read the preference from
    adw-gtk-theme xdg-desktop-portal-gtk
    # The shell: zsh, plus the fuzzy finder, ls icons and greeting zsh/.zshrc uses
    zsh fzf lsd fastfetch
)

# Optional: apps opened by shortcuts and Waybar clicks. You are asked first.
optional_packages=(
    firefox librewolf dolphin qalculate-gtk             # browser, files, calculator
    grim slurp swappy jq                      # screenshots (jq finds the active window)
    pavucontrol network-manager-applet        # audio and network settings
    btop nvtop                                # system monitors
    code
    imagemagick                               # ./install.sh wallpaper with non-JPEG images
    gnome-keyring
)

# Optional AUR packages. Installed with paru or yay if one is present.
optional_aur_packages=(wlogout psysonic rose-pine-hyprcursor)

# The wallpaper. Kept outside the repo because it is a personal image. The desktop
# and lock screen read it here; the SDDM theme gets a copy, because the login
# screen cannot read your home folder.
lock_wallpaper=$HOME/.local/share/hyprlock/wallpaper.jpg
sddm_theme_dir=/usr/share/sddm/themes/sugar-candy-dotfiles
old_wallpaper=$HOME/.config/hypr/wallpaper_effects/.wallpaper_current

# --- Helpers ------------------------------------------------------------------

say() { printf '==> %s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# True if $1 is a symlink that points into this repo (i.e. we created it).
is_our_link() { [[ -L $1 && $(readlink -f "$1") == "$repo"/* ]]; }

# Rename whatever is at $1 to $1.bak-<date>, unless it is already our link.
stamp=$(date +%Y%m%d-%H%M%S)
move_aside() {
    if is_our_link "$1"; then
        say "Already linked: $1"
    elif [[ -e $1 || -L $1 ]]; then
        say "Backing up $1 -> $1.bak-$stamp"
        mv "$1" "$1.bak-$stamp"
    fi
}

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
    local app
    for app in "${apps[@]}"; do
        move_aside "$HOME/.config/$app"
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

    set_dark_mode

    say "Done. Sign out and back in to load the new desktop."
}

# Ask apps to use dark mode. These are saved in your user settings (dconf), not
# in ~/.config files, so they cannot be linked. unlink leaves them alone. To undo:
#   gsettings reset org.gnome.desktop.interface color-scheme
#   gsettings reset org.gnome.desktop.interface gtk-theme
set_dark_mode() {
    local schema=org.gnome.desktop.interface
    say "Setting dark mode"
    # color-scheme covers browsers and newer apps, gtk-theme covers GTK 3 apps.
    if ! { gsettings set "$schema" color-scheme prefer-dark &&
           gsettings set "$schema" gtk-theme adw-gtk3-dark; }; then
        say "Could not set dark mode. Run ./install.sh link again from the desktop."
    fi
}

install_shell() {
    command -v git >/dev/null || die "git is not installed. Run: ./install.sh packages"
    local zsh_path
    zsh_path=$(command -v zsh) || die "zsh is not installed. Run: ./install.sh packages"

    # Oh My Zsh's own installer would replace ~/.zshrc and change the shell
    # itself, so clone it directly instead.
    if [[ -d $omz_dir ]]; then
        say "Oh My Zsh already installed: $omz_dir"
    else
        say "Installing Oh My Zsh"
        git clone --depth 1 "$omz_url" "$omz_dir"
    fi

    local url name
    for url in "${omz_custom_plugins[@]}"; do
        name=$(basename "$url" .git)
        if [[ ! -d $omz_dir/custom/plugins/$name ]]; then
            say "Installing the $name plugin"
            git clone --depth 1 "$url" "$omz_dir/custom/plugins/$name"
        fi
    done

    move_aside "$HOME/.zshrc"
    is_our_link "$HOME/.zshrc" || ln -s "$repo/zsh/.zshrc" "$HOME/.zshrc"

    # chsh asks for your password. The new shell applies from your next login.
    if [[ $(getent passwd "$USER" | cut -d: -f7) == "$zsh_path" ]]; then
        say "zsh is already your login shell"
    else
        say "Making zsh your login shell"
        chsh -s "$zsh_path"
    fi
}

set_wallpaper() {
    local image=${1:-}
    [[ -f $image ]] || die "Usage: ./install.sh wallpaper <image>"

    # Hyprlock and SDDM read the file as a JPEG, so convert anything else.
    mkdir -p "$(dirname "$lock_wallpaper")"
    if [[ $(file --brief --mime-type "$image") == image/jpeg ]]; then
        install -m600 "$image" "$lock_wallpaper"
    else
        command -v magick >/dev/null || die "Only JPEGs work without ImageMagick. Install it: sudo pacman -S imagemagick"
        magick "$image" -quality 92 "$lock_wallpaper"
        chmod 600 "$lock_wallpaper"
    fi
    say "Lock screen wallpaper set"

    # The desktop. awww remembers it after a restart.
    local setter
    for setter in awww swww; do
        if command -v "$setter" >/dev/null && "$setter" query >/dev/null 2>&1; then
            "$setter" img "$lock_wallpaper"
            say "Desktop wallpaper set"
            break
        fi
    done

    # The login screen, if its theme is installed.
    if [[ -d $sddm_theme_dir ]]; then
        say "Copying it to the login screen (uses sudo)"
        sudo install -Dm644 "$lock_wallpaper" "$sddm_theme_dir/Backgrounds/dotfiles.jpg"
        sudo sed -i '/^Background=/d; /^\[General\]/a Background="Backgrounds/dotfiles.jpg"' \
            "$sddm_theme_dir/theme.conf.user"
    else
        say "Login screen theme not installed. ./install.sh sddm will use this wallpaper."
    fi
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

    # Oh My Zsh and the login shell stay. To switch back: chsh -s /bin/bash
    if is_our_link "$HOME/.zshrc"; then rm "$HOME/.zshrc"; fi

    # Point the user at any backups they may want back.
    local backups=("$HOME"/.config/*.bak-* "$HOME"/.zshrc.bak-*)
    local backup listed=
    for backup in "${backups[@]}"; do
        [[ -e $backup ]] || continue   # an unmatched pattern stays literal
        [[ $listed ]] || say "Backups you can rename back into place:"
        listed=1
        printf '    %s\n' "$backup"
    done
}

# --- Main ---------------------------------------------------------------------

[[ $EUID != 0 ]] || die "Run as your normal user, not root. The script uses sudo when needed."

case ${1:-all} in
    all)      install_packages; link_configs; install_shell ;;
    packages) install_packages ;;
    link)     link_configs ;;
    shell)    install_shell ;;
    unlink)   unlink_configs ;;
    sddm)     exec bash "$repo/sddm/install.sh" ;;
    wallpaper) set_wallpaper "${2:-}" ;;
    *)        sed -n '3,15p' "$0"; exit 1 ;;   # print the usage block at the top
esac
