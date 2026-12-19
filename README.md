# Arch Linux desktop dotfiles

Hyprland 0.57 Lua configuration, Kitty, Rofi and Waybar, with an optional Sugar Candy login screen. The [shortcut sheet](docs/Hyprland-Shortcuts.pdf) covers all the desktop controls.

| Keys | Action |
| --- | --- |
| Super + Enter / Super + Shift + Enter | Open tiled / floating Kitty |
| Super + D / Super + V | Open the launcher / clipboard history |
| Super + N | Toggle SwayNC |
| Super + M | Toggle Psysonic on the music workspace |
| Super + U | Toggle the separate scratchpad |
| Super + C | Open a floating calculator |
| Super + Esc | Lock with Hyprlock |

## Install the desktop

Start with a working Arch Linux Hyprland session and a systemd user manager. Keep the checkout in a permanent directory outside `~/.config`. The installer runs as the desktop user.

```bash
sudo pacman -S --needed git stow jq python hyprland hyprlock hypridle hyprpolkitagent \
  kitty rofi waybar swaync wl-clipboard cliphist grim slurp swappy libnotify \
  wireplumber pavucontrol btop nvtop ttf-jetbrains-mono ttf-jetbrains-mono-nerd \
  ttf-fantasque-nerd ttf-victor-mono-nerd otf-font-awesome noto-fonts-emoji

git clone https://github.com/plierctl/dotfiles.git ~/repos/dotfiles
cd ~/repos/dotfiles
./install.sh --check
```

Hyprland selects each display's preferred resolution and refresh rate, places displays automatically and requests VRR at 1× scale. Check the active modes with `hyprctl monitors`. A monitor can prefer a lower refresh rate than its maximum. If you want to prioritize refresh rate, see [Hyprland's monitor modes](https://wiki.hypr.land/0.57.0/configuring/core/monitors/modes/).

Review Waybar's temperature sensor paths and the commands at the top of [hyprland.lua](config/hypr/hyprland.lua). The shortcuts use Firefox, Dolphin, Qalculate GTK, Psysonic and wlogout. Install the ones you use or replace their commands. The wallpaper daemon uses awww or swww. Start only one notification daemon. The existing SwayNC settings are left alone.

Save your work and sign out of the graphical session. From a TTY logged in as the same user, run the installer, then sign in again.

```bash
cd ~/repos/dotfiles
./install.sh --apply
```

- Stow links each of `~/.config/{hypr,kitty,rofi,waybar}` to the corresponding directory in `config/`. Edits and new files appear in the checkout immediately.
- Existing directories or links move into one `~/.config/desktop-backup.*` directory. Keep the printed `--restore` command. The installer also links two user units and enables the weather timer described below.
- To reuse a local wallpaper, the installer looks for the previous `~/.config/hypr/wallpaper_effects/.wallpaper_current` before moving your config. Alternatively use `./install.sh --apply --wallpaper /path/to/wallpaper.jpg`. The image stays in `~/.local/share/hyprlock/wallpaper.jpg`. An existing local image is preserved. Without an image the lock screen uses its dark background color.
- Check `hyprctl configerrors`, Super + Esc and `loginctl lock-session` before relying on automatic locking. Hypridle warns after nine minutes, locks at ten and turns off the displays 30 seconds later.
- To undo the desktop setup, sign out and run `./install.sh --restore ~/.config/desktop-backup.XXXXXXXX` using the exact directory printed during installation. This disables the weather timer and restores previous app directories. It keeps your checkout, personal wallpaper and any separate SDDM selection.

## Lock screen and weather

The lock screen keeps the stacked 12-hour clock, date, uptime, user label, translucent password field, weather panel and saved Wallust colors. Widget positions follow each display. Super + Esc and Hypridle use [lock.py](config/hypr/scripts/lock.py) to size label fonts for each active output at lock time. The background and password field apply to all displays. Re-lock after connecting a new display to size its clock. If detection fails, both launch commands fall back to plain `hyprlock` with the original 1440p font sizes. For a manual lock with adaptive fonts, use `loginctl lock-session` while Hypridle is running.

A systemd **user** timer runs shortly after activation and every 15 minutes, even when Waybar has no weather module. Hyprlock rereads the local cache every 30 seconds. A failed fetch leaves the last good reading in place. Readings over 30 minutes old are marked as cached and readings over six hours old are hidden.

The timer uses [IPinfo](https://ipinfo.io/) to estimate a city from the public IP unless a local location file exists. It sends rounded coordinates to [Open-Meteo](https://open-meteo.com/) for Fahrenheit weather and optional US AQI. Air quality data comes from [CAMS via Open-Meteo](https://open-meteo.com/en/docs/air-quality-api). No API keys are required. For a fixed location or to skip IP lookup, put one line of decimal latitude and longitude separated by a comma in `~/.config/hypr-weather/location` **before** applying. This file and `~/.cache/hyprlock/weather` stay outside the checkout.

```bash
systemctl --user list-timers --all hyprlock-weather.timer
systemctl --user start hyprlock-weather.service
python3 ~/.config/hypr/scripts/weather.py
journalctl --user -u hyprlock-weather.service -n 20 --no-pager
```

To pause background lookups use `systemctl --user disable --now hyprlock-weather.timer`. Running `--apply` enables it again.

## Optional SDDM login theme

[Marian Arlt's Sugar Candy](https://framagit.org/MarianArlt/sddm-sugar-candy) is pinned as a Git submodule. Use the Git checkout for this step. The script initializes the submodule on demand and retries the same revision via a [mirror](https://github.com/zvolin/sddm-sugar-candy) if needed. The [theme override](sddm/theme.conf.user) selects a 12-hour clock. The installer removes the fixed QML dimensions from the exported copy so SDDM can size the greeter on each display. Upstream supplies the mountain image and original styling.

```bash
./install.sh --sddm
sddm-greeter --test-mode --theme /usr/share/sddm/themes/sugar-candy-dotfiles
```

This separate step uses sudo for Arch packages, a root-owned copy of the theme and `/etc/sddm.conf.d/90-dotfiles-sugar-candy.conf`. It checks for conflicting settings, including a higher-priority `/etc/sddm.conf`. The original QML uses the **Qt 5** greeter. Preview it from a graphical session before rebooting.

The script leaves the active display manager running and does not switch display managers. If SDDM is already selected, the theme takes effect on the next SDDM start. Check with `systemctl status display-manager`. To return to the earlier selection, remove only the drop-in installed here.

```bash
sudo rm -- /etc/sddm.conf.d/90-dotfiles-sugar-candy.conf
```

## Edit and test

If upgrading from the fixed-resolution version, run `git pull --ff-only` from this checkout. Sign out and back in to refresh both Hyprland and Hypridle. If you installed Sugar Candy, rerun `./install.sh --sddm` to update its system copy. The installer stops if it detects local edits to the installed `Main.qml`.

Edit the live files as usual. Review `git status --short` and `git diff --cached` before publishing. Select files explicitly. Keep local credentials, clipboard data and personal images out of Git. Run `hyprctl reload` after Hyprland edits. Rerun `--sddm` after changing the system theme override.

The following checks use temporary directories and simulated API responses. The installer tests need Git, Bash, GNU Stow, Python and jq. They substitute the desktop services and privileged commands.

```bash
python3 -m unittest discover -s tests -v
bash tests/install.sh
bash tests/sddm.sh
systemd-analyze --user verify systemd/user/hyprlock-weather.*
```

## Credits

The app themes are adapted from [JaKooLit Hyprland-Dots](https://github.com/JaKooLit/Hyprland-Dots), including [SherLock707](https://github.com/SherLock707)'s lock layout and [adi1090x's Rofi themes](https://github.com/adi1090x/rofi). Changes include the Lua shortcuts, self-contained Waybar actions, a private wallpaper path, the weather timer and a replacement weather script. See [COPYING](COPYING) for GPLv3. Sugar Candy retains its own upstream license and credits.
