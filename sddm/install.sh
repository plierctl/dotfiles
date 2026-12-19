#!/usr/bin/env bash
# Optional system-wide greeter. Never restart a display manager from this script.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
die() { printf '%s\n' "$*" >&2; exit 1; }
[[ $EUID != 0 ]] || die 'Run ./install.sh --sddm as your desktop user.'
for tool in git python3 sudo pacman; do
    command -v "$tool" >/dev/null || die "Missing $tool"
done

name=sugar-candy-dotfiles
themes=/usr/share/sddm/themes
target=$themes/$name
file=90-dotfiles-sugar-candy.conf
drop=/etc/sddm.conf.d/$file
vendor=vendor/sugar-candy
pin=$(git rev-parse "HEAD:$vendor") || die 'Use a Git clone with its Sugar Candy submodule.'
if [[ -L $drop || ( -e $drop && ! -f $drop ) ]]; then die "Unexpected $drop"; fi
if [[ -f $drop ]] && ! cmp -s -- "sddm/$file" "$drop"; then die "Keeping existing $drop"; fi

# Refuse to silently lose to a different ThemeDir or a higher-priority Current.
python3 - "$drop" "$themes" "$name" <<'PY'
from configparser import ConfigParser
from pathlib import Path
import sys

drop, themes, name = sys.argv[1:]
conf = ConfigParser(interpolation=None, strict=False, allow_no_value=True)
for directory in (Path("/usr/lib/sddm/sddm.conf.d"), Path(drop).parent):
    paths = {p for p in directory.glob("*") if p.is_file() and not p.name.startswith(".")}
    if directory == Path(drop).parent:
        paths.add(Path(drop))
    for p in sorted(paths):
        if p == Path(drop):
            conf.read_dict({"Theme": {"Current": name}})
        else:
            with p.open() as stream:
                conf.read_file(stream)
legacy = Path("/etc/sddm.conf")
if legacy.is_file():
    with legacy.open() as stream:
        conf.read_file(stream)
if (conf.get("Theme", "Current", fallback="") != name or
        conf.get("Theme", "ThemeDir", fallback=themes).rstrip("/") != themes):
    sys.exit("Another SDDM config overrides Current or ThemeDir. Check /etc/sddm.conf and /etc/sddm.conf.d first.")
PY

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
if ! git submodule update --init --checkout -- "$vendor"; then
    # Framagit sometimes rate-limits Git clients. Accept only the same pinned object.
    echo 'Trying the read-only mirror for the identical commit.'
    git -c url.https://github.com/zvolin/sddm-sugar-candy.git.insteadOf=https://framagit.org/MarianArlt/sddm-sugar-candy.git \
        submodule update --init --checkout -- "$vendor"
fi
[[ $(git -C "$vendor" rev-parse HEAD) == "$pin" ]] || die 'Unexpected submodule revision.'
# Export committed data only. Never install .git or uncommitted files from the checkout.
mkdir "$tmp/theme"
git -C "$vendor" archive "$pin" | tar -xf - -C "$tmp/theme"
for item in Main.qml metadata.desktop theme.conf Backgrounds/Mountain.jpg Components/Input.qml; do
    [[ -s $tmp/theme/$item ]] || die "Incomplete theme, missing $item"
done
[[ -z $(find "$tmp/theme" -type l -print -quit) ]] || die 'Unexpected theme symlink.'
# SDDM creates a QQuickView per display and resizes its root item. Remove the
# pinned theme's fixed dimensions and broken Screen.ScreenWidth fallback.
cp "$tmp/theme/Main.qml" "$tmp/upstream.qml"
python3 - "$tmp/theme/Main.qml" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
qml = path.read_text(encoding="utf-8")
fixed = """    height: config.ScreenHeight || Screen.height
    width: config.ScreenWidth || Screen.ScreenWidth"""
if qml.count(fixed) != 1:
    sys.exit("Unrecognized Sugar Candy layout. Keeping the current greeter.")
path.write_text(qml.replace(fixed, "    // Modified by dotfiles to follow SDDM's per-screen view."), encoding="utf-8")
PY
printf '%s\n' "$pin" > "$tmp/theme/.dotfiles-revision"
install -m644 sddm/theme.conf.user "$tmp/theme/theme.conf.user"
chmod -R u=rwX,go=rX "$tmp/theme"
if [[ -e $target || -L $target ]]; then
    [[ -d $target && ! -L $target ]] || die "Unexpected $target"
    cmp -s "$target/.dotfiles-revision" "$tmp/theme/.dotfiles-revision" ||
        die "Keeping existing $target. Move it aside to install this revision."
    [[ ! -L $target/theme.conf.user ]] || die 'Unexpected theme settings symlink.'
    [[ -f $target/Main.qml && ! -L $target/Main.qml ]] || die 'Unexpected theme layout path.'
    cmp -s "$target/Main.qml" "$tmp/upstream.qml" || cmp -s "$target/Main.qml" "$tmp/theme/Main.qml" ||
        die "Keeping locally modified $target/Main.qml. Back it up and move the theme aside first."
fi

# Original Sugar Candy uses the Qt 5 greeter and QtGraphicalEffects.
deps=(sddm qt5-declarative qt5-quickcontrols2 qt5-graphicaleffects qt5-svg noto-fonts)
if pacman -Si qt5-virtualkeyboard >/dev/null 2>&1; then deps+=(qt5-virtualkeyboard); fi
sudo pacman -S --needed "${deps[@]}"
command -v sddm-greeter >/dev/null || die 'Missing Qt 5 greeter. Keeping the current theme.'
if [[ ! -d $target ]]; then
    sudo install -d -m755 "$themes"
    sudo cp -RT --no-preserve=ownership "$tmp/theme" "$target"
else
    for item in Main.qml metadata.desktop theme.conf Backgrounds/Mountain.jpg Components/Input.qml; do
        [[ -s $target/$item ]] || die "Incomplete $target. Move it aside and rerun."
    done
    if ! cmp -s "$target/Main.qml" "$tmp/theme/Main.qml"; then
        sudo install -m644 "$tmp/theme/Main.qml" "$target/Main.qml"
    fi
    sudo install -m644 sddm/theme.conf.user "$target/theme.conf.user"
fi
sudo install -Dm644 "sddm/$file" "$drop"
printf 'Sugar Candy selected for the next SDDM start. No services restarted.\nPreview with  sddm-greeter --test-mode --theme %q\nUndo selection with  sudo rm -- %q\n' "$target" "$drop"
