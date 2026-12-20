# Arch Linux desktop dotfiles

Hyprland, Kitty, Rofi and Waybar, with an optional Sugar Candy login screen. All shortcuts are in the [shortcut sheet](docs/Hyprland-Shortcuts.pdf).

| Keys | Action |
| --- | --- |
| Super + Enter | Terminal (add Shift for floating) |
| Super + D / Super + V | Launcher / clipboard history |
| Super + N | Notifications |
| Super + M | Music (Psysonic) |
| Super + U | Scratchpad |
| Super + C | Calculator |
| Super + Esc | Lock screen |

## Install

On Arch Linux, as your normal user (not root):

```bash
git clone https://github.com/plierctl/dotfiles.git ~/repos/dotfiles
cd ~/repos/dotfiles
./install.sh
```

Then sign out and back in.

| Command | What it does |
| --- | --- |
| `./install.sh` | `packages`, then `link` |
| `./install.sh packages` | Installs required packages, then asks about optional apps |
| `./install.sh link` | Links the configs into `~/.config` and starts the weather timer |
| `./install.sh unlink` | Removes the links and stops the timer |
| `./install.sh sddm` | Installs the optional login screen theme |

Any existing config folders are renamed to `<name>.bak-<date>`, never deleted. To change what gets installed, edit the package lists at the top of `install.sh`.

## Lock screen

- **Wallpaper:** put an image at `~/.local/share/hyprlock/wallpaper.jpg`. Without one, the lock screen uses a dark background.
- **Weather:** refreshes every 15 minutes from [Open-Meteo](https://open-meteo.com/), with no API key. It guesses your location from your IP address. To set it yourself, put `latitude,longitude` in `~/.config/hypr-weather/location`.
- **Auto-lock:** the screen locks after 10 idle minutes and the displays turn off 30 seconds later.

## Login screen (optional)

```bash
./install.sh sddm
sddm-greeter --test-mode --theme /usr/share/sddm/themes/sugar-candy-dotfiles   # preview
```

The theme takes effect the next time SDDM starts. To undo:

```bash
sudo rm /etc/sddm.conf.d/90-dotfiles-sugar-candy.conf
```

## Credits

Themes adapted from [JaKooLit Hyprland-Dots](https://github.com/JaKooLit/Hyprland-Dots), [SherLock707](https://github.com/SherLock707) and [adi1090x's Rofi themes](https://github.com/adi1090x/rofi). Login theme: [Sugar Candy](https://framagit.org/MarianArlt/sddm-sugar-candy) by Marian Arlt. Licensed GPLv3, see [COPYING](COPYING).
