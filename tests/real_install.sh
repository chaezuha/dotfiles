#!/usr/bin/env bash
# Runs the real installer and checks the result. For the throwaway containers
# in .github/workflows/test.yml only: it changes the home folder and the system.
set -euo pipefail
if [ "${CI:-}" != true ]; then
    echo "This runs the real installer and is only for CI containers." >&2
    exit 1
fi
cd "$(dirname "$0")/.."

check() {
    if ! "$@"; then
        printf 'FAIL: %s\n' "$*" >&2
        exit 1
    fi
}

# The signing check at the end of install.sh needs a key in an agent.
mkdir -m 700 "$HOME/.ssh"
ssh-keygen -q -t ed25519 -N '' -f "$HOME/.ssh/id_ed25519"
eval "$(ssh-agent -s)" >/dev/null
trap 'ssh-agent -k >/dev/null' EXIT
ssh-add -q "$HOME/.ssh/id_ed25519"

printf '# my old setting\n' >"$HOME/.zshrc"

for run in first second; do
    printf '\n##### %s run #####\n' "$run"
    ./install.sh </dev/null
done

printf '\n##### checks #####\n'
# The old .zshrc was backed up once, and copied to .zshrc.local.
check grep -qx '# my old setting' "$HOME/.zshrc.bak"
check grep -qx '# # my old setting' "$HOME/.zshrc.local"
check test ! -e "$HOME/.zshrc.bak.1"

for file in shell/.zshrc shell/.zprofile gitconfig/.gitconfig gitignore/.config/git/ignore \
            nvim/.config/nvim/init.lua starship/.config/starship.toml \
            dux/.config/dms/settings.json; do
    check test "$HOME/${file#*/}" -ef "$file"
done

for face in Regular Bold Italic BoldItalic; do
    check test -s "$HOME/.local/share/fonts/JetBrainsMonoNerdFont/JetBrainsMonoNerdFont-$face.ttf"
done

login_shell="$(getent passwd "$(id -un)" | cut -d: -f7)"
check test "${login_shell##*/}" = zsh
check grep -qx "$login_shell" /etc/shells

# Everything is found and runs from a fresh login shell, as in a new terminal.
for tool in nvim starship delta rg fd fzf zoxide gh; do
    check zsh -lic "$tool --version >/dev/null"
done
check zsh -lic 'nvim --headless -u NONE -i NONE -n -c "if has(\"nvim-0.12\") | q | else | cq | endif"'

# zsh starts quietly. Older fzf complains about zle only without a terminal.
errors="$(zsh -lic true 2>&1 >/dev/null | grep -v "can't change option: zle" || :)"
check test -z "$errors"
echo "All good."
