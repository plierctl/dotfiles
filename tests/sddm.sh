#!/usr/bin/env bash
set -euo pipefail
# Exercise SDDM deployment with an isolated config root and a Git submodule fixture.
# No root commands, network downloads or live logins.
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
export GIT_CONFIG_NOSYSTEM=true
mkdir -p "$HOME" "$tmp"/{bin,remote,repo,root/etc/sddm.conf.d}
export PATH="$tmp/bin:$PATH"
export GIT_AUTHOR_NAME=Test GIT_COMMITTER_NAME=Test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_EMAIL=test@example.com
export GIT_ALLOW_PROTOCOL=file GIT_CONFIG_COUNT=0
cat > "$tmp/bin/sudo" <<'END'
#!/usr/bin/env bash
set -eu
echo "$@" >> "$HOME/operations"
case $1 in
    pacman) exit 0 ;;
    install|cp)
        [[ ${!#} == "$HOME/../root/"* ]] || exit 10
        exec "$@" ;;
    *) exit 52 ;;
esac
END
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/pacman"
cp "$tmp/bin/pacman" "$tmp/bin/sddm-greeter"
chmod +x "$tmp/bin/"*
cd "$tmp/remote"
git init -qb main
mkdir -p Components Backgrounds
for file in Components/Input.qml Backgrounds/Mountain.jpg theme.conf metadata.desktop; do echo demo > "$file"; done
cat > Main.qml <<'EOF'
Pane {
    height: config.ScreenHeight || Screen.height
    width: config.ScreenWidth || Screen.ScreenWidth
}
EOF
git add .
git commit -qm 'Theme fixture'
pin=$(git rev-parse HEAD)
cd "$tmp/repo"
cp -R "$root/"{install.sh,sddm,.gitmodules} .
git init -qb main
sed -i -e "s|/usr/share/sddm/themes|$HOME/../root/usr/share/sddm/themes|g" -e "s|/etc/sddm|$HOME/../root/etc/sddm|g" -e "s|/usr/lib/sddm/|$HOME/../root/usr/lib/sddm/|g" -e "s|https://github.com/zvolin/sddm-sugar-candy.git|file://$tmp/remote|g" sddm/install.sh
git add .
git update-index --add --cacheinfo 160000,"$pin",vendor/sugar-candy
git commit -qm 'Test fixture with pinned submodule'
echo -e '[Theme]\nCurrent=other' > "$tmp/root/etc/sddm.conf"
if ./install.sh --sddm >"$tmp/log" 2>&1; then exit 3; fi
grep -q 'overrides' "$tmp/log"
[[ ! -f $HOME/operations ]]
rm "$tmp/root/etc/sddm.conf"
./install.sh --sddm > "$tmp/out" 2> "$tmp/err" || { cat "$tmp/err"; exit 12; }
grep -q 'Trying the read-only mirror' "$tmp/out"
grep -q 'qt5-graphicaleffects' "$HOME/operations"
grep -q 'qt5-quickcontrols2' "$HOME/operations"
target="$tmp/root/usr/share/sddm/themes/sugar-candy-dotfiles"
drop="$tmp/root/etc/sddm.conf.d/90-dotfiles-sugar-candy.conf"
test -f "$target/Main.qml"
if grep -Eq 'ScreenWidth|ScreenHeight' "$target/Main.qml" "$target/theme.conf.user"; then exit 6; fi
grep -q 'Screen.ScreenWidth' vendor/sugar-candy/Main.qml
test ! -e "$target/.git"
cmp sddm/theme.conf.user "$target/theme.conf.user"
cmp sddm/90-dotfiles-sugar-candy.conf "$drop"
[[ $(cat "$target/.dotfiles-revision") == "$pin" ]]
# Simulate a checkout previously installed with the unmodified upstream QML.
cp vendor/sugar-candy/Main.qml "$target/Main.qml"
echo 'ScreenWidth="2560"' >> "$target/theme.conf.user"
./install.sh --sddm >/dev/null
if grep -Eq 'ScreenWidth|ScreenHeight' "$target/Main.qml" "$target/theme.conf.user"; then exit 7; fi
./install.sh --sddm >/dev/null
echo '// local edit' >> "$target/Main.qml"
if ./install.sh --sddm >"$tmp/log" 2>&1; then exit 8; fi
grep -q 'Keeping locally modified' "$tmp/log"
grep -q 'local edit' "$target/Main.qml"
echo 'conflict' > "$drop"
if ./install.sh --sddm >"$tmp/log" 2>&1; then exit 4; fi
grep -q 'Keeping existing' "$tmp/log"
grep -q conflict "$drop"
echo "SDDM dry run with local gitlink, mirror retry, rerun, no overwrite and precedence conflict passed"
