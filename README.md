# Arch Linux desktop dotfiles

Hyprland, Kitty, Rofi, Waybar, wlogout and Zsh (Oh My Zsh), with an optional Sugar Candy login screen. All shortcuts are in the [shortcut sheet](docs/Hyprland-Shortcuts.pdf).

| Keys | Action |
| --- | --- |
| Super + Enter | Terminal (add Shift for floating) |
| Super + D / Super + V | Launcher / clipboard history |
| Super + N | Notifications |
| Super + M | Music (Psysonic) |
| Super + U | Scratchpad |
| Super + C | Calculator |
| Super + Esc | Lock screen |
| Ctrl + Alt + Delete | Power menu (wlogout) |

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
| `./install.sh` | `packages`, `link`, then `shell` |
| `./install.sh packages` | Installs required packages, then asks about optional apps |
| `./install.sh link` | Links the configs into `~/.config`, starts the weather timer and sets dark mode |
| `./install.sh shell` | Installs Oh My Zsh, links `~/.zshrc` and makes zsh your login shell (asks for your password) |
| `./install.sh unlink` | Removes the links and stops the timer. Oh My Zsh, your login shell and dark mode stay as they are |
| `./install.sh sddm` | Installs the optional login screen theme, using your wallpaper as its background |
| `./install.sh wallpaper <image>` | Sets the wallpaper for the desktop, lock screen and login screen |

Any existing config folders and `~/.zshrc` are renamed to `<name>.bak-<date>`, never deleted. To change what gets installed, edit the package lists at the top of `install.sh`.

## Adding an app

Every folder in `config/` is linked to `~/.config/<folder>` by [GNU Stow](https://www.gnu.org/software/stow/). To add an app (btop in this example):

1. Move its config into the repo:

   ```bash
   mv ~/.config/btop config/btop
   ```

2. Link it back into place, from the repo folder. Run either one; both are safe to repeat:

   ```bash
   ./install.sh link
   stow --dir="$PWD" --target="$HOME/.config" --restow config   # the same link step, nothing else
   ```

   On a machine where only some apps are linked so far, `./install.sh link` also replaces the others (their old folders are backed up). Stow alone still tries to link every folder in `config/`, but stops without changing anything if an unlinked one is in the way.

   Check it with `ls -l ~/.config/btop`, which should point into the repo.

3. Update `install.sh` so a fresh machine gets it too:
   - Add the folder name to `apps=(...)`. On other machines, this moves their existing `~/.config/btop` aside before linking. Without it, Stow either stops with a conflict or mixes its links into the old folder.
   - Add the package to `required_packages`, `optional_packages` or, if it is only in the AUR, `optional_aur_packages`.

4. Add the folder name to both `for app in ...` lines in `tests/install.sh`.

5. Keep caches, history and secrets out of Git: add them to `.gitignore` before committing. Check with `git status`.

## Lock screen

- **Wallpaper:** `./install.sh wallpaper ~/Pictures/some-image.png` sets one image for the desktop, the lock screen and, if installed, the login screen. Images that are not JPEGs need ImageMagick. Without a wallpaper, the lock screen uses a dark background.
- **Weather:** refreshes every 15 minutes from [Open-Meteo](https://open-meteo.com/), with no API key. It guesses your location from your IP address. To set it yourself, put `latitude,longitude` in `~/.config/hypr-weather/location`.
- **Idle:** a warning at 5 idle minutes, then the screen locks and the displays turn off at 6 minutes. The PC suspends at 15 minutes.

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

Themes adapted from [JaKooLit Hyprland-Dots](https://github.com/JaKooLit/Hyprland-Dots), [SherLock707](https://github.com/SherLock707) and [adi1090x's Rofi themes](https://github.com/adi1090x/rofi). Power menu theme from [RealShuzzy/build-wlogout](https://github.com/RealShuzzy/build-wlogout) (MIT). Login theme: [Sugar Candy](https://framagit.org/MarianArlt/sddm-sugar-candy) by Marian Arlt. Licensed GPLv3, see [COPYING](COPYING).
