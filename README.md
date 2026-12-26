# dotfiles

My configs for zsh, git, neovim, starship and ghostty. Managed with [GNU Stow](https://www.gnu.org/software/stow/), plus an install script so I can get a new machine (Mac or Linux) set up without thinking about it.

## Setup

```sh
git clone https://github.com/chaezuha/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

Then open a new terminal (on Linux, log out and back in so zsh becomes the login shell) and run `nvim` once to let LazyVim pull its plugins.

The script installs everything with whatever package manager the system has (Homebrew, dnf or apt), grabs JetBrainsMono Nerd Font, and stows the configs. It's fine to run again whenever. Anything already sitting where a symlink needs to go gets moved to `<file>.bak` first, so nothing gets clobbered.

You need git, Homebrew on a Mac, `sudo` on Linux, and an SSH key at `~/.ssh/id_ed25519` loaded into your agent.

On Fedora Silverblue it works differently (everything lives in distroboxes), see [Fedora Silverblue](#fedora-silverblue).

### If it says "signing setup incomplete"

I sign commits with my SSH key, and the script does a test signature at the end. If that fails the configs are still installed, git just can't sign yet. Usually `ssh-add ~/.ssh/id_ed25519` and re-running fixes it. If you don't want signing, put `commit.gpgsign = false` in `~/.gitconfig.local`.

## What's in here

Each top-level folder (except `silverblue/` and `tests/`) is a stow package, and whatever's inside it gets symlinked into `~` at the same path. So `nvim/.config/nvim/init.lua` ends up at `~/.config/nvim/init.lua`. `.stowrc` points stow at `~`, so it works from wherever the repo is cloned.

To add a new one, make a folder that mirrors the home-dir path (e.g. `tmux/.config/tmux/tmux.conf`), then `stow tmux`. Add it to `STOW_PACKAGES` in `install.sh` so the installer picks it up too.

| Package | Goes to | |
| --- | --- | --- |
| `shell` | `~/.zshrc`, `~/.zprofile`, `~/.config/shell/` | zsh with autosuggestions, syntax highlighting, fzf, zoxide |
| `starship` | `~/.config/starship.toml` | gruvbox-rainbow prompt |
| `nvim` | `~/.config/nvim/` | LazyVim, Catppuccin Mocha, format on save |
| `gitconfig` | `~/.gitconfig` | delta pager, nvim editor, SSH signing, rebase on pull |
| `gitignore` | `~/.config/git/ignore` | global ignores for OS/editor junk |
| `ghostty` | `~/.config/ghostty/config` | Mac only |
| `dux` | `~/.config/dms/` | Dux Shell settings, Linux only |

Bash isn't touched.

## Per-machine stuff

Anything that only belongs on one machine (work email, extra PATH entries, etc.) goes in a `.local` file. These aren't tracked and get sourced last:

- `~/.gitconfig.local`
- `~/.zshrc.local`
- `~/.zprofile.local` (PATH and other login-shell env)

If the installer had to move an old `.zshrc` or `.zprofile` out of the way, it copies it into the matching `.local` file with everything commented out, so I can pick out what I still want.

Shell changes for every machine go in `shell/.zshrc` (or `shell/.config/shell/*.sh`) and get committed. Changes for just this machine go in the `.local` files.

**Heads up:** `~/.zshrc` is a symlink into this repo, so tools that append to it (rustup, nvm, conda...) end up editing the repo. Check `git diff` before committing and move anything machine-specific into `~/.zshrc.local`. `~/.cargo/env` is already sourced, so the line rustup adds can just be deleted.

## Distro quirks

- **Debian/Ubuntu:** `fd` is called `fdfind`, so it gets symlinked to `~/.local/bin/fd`. Older releases without `git-delta`, `gh` or `zoxide` packages just skip them.
- **Any Linux:** starship comes from its official installer unless 1.23+ is already there. If the distro doesn't package delta or a new enough neovim (0.12+, which the locked plugins need), those get installed under `~/.local` too. The neovim release binary needs glibc 2.34+.
- **tree-sitter CLI:** nvim-treesitter needs 0.26.1+, so the apt package is only installed when it's that new (Fedora's is). Otherwise LazyVim installs its own through mason the first time `nvim` starts (that binary needs glibc 2.39+).

## Fedora Silverblue

The host is immutable, so I keep it nearly bare (bash, distrobox, the font) and do everything else in two [distroboxes](https://distrobox.it/), defined in `distrobox.ini`:

- **`main`** is the daily driver. It shares the real home, so it behaves like a normal install.
- **`dev`** is for programming languages. It gets its own home at `~/distrobox/dev`, so all the `~/.cargo`, `~/.npm`, `~/.gradle` junk stays out of the real one. Deleting the box and that folder wipes it completely.

Setting it up goes:

1. On the host, run `./install.sh` (it only does the font here), then `./silverblue/host.sh` to layer distrobox, then reboot.
2. Run `./silverblue/assemble.sh` to create both boxes.
3. In `main`, run `~/dotfiles/install.sh`. This also exports `nvim` to the host, so it works from a plain terminal.
4. In `dev`, run `"$DISTROBOX_HOST_HOME/dotfiles/install.sh"`, because `~/dotfiles` isn't linked into `dev` until that first run.

To move the boxes to a new Fedora release, rebuild them instead of upgrading in place. A rebuild keeps the home (and `~/distrobox/dev`) but wipes everything else: every package, including ones you installed yourself with `dnf install`, and any repos you added. Save those first:

1. In each box, save the packages and repos you added. Both land in that box's home:

   ```sh
   touch ~/.dnf-baseline.txt
   dnf repoquery --userinstalled --queryformat '%{name}\n' | sort |
       comm -13 ~/.dnf-baseline.txt - > ~/dnf-packages.txt
   rm -rf ~/dnf-repos && mkdir ~/dnf-repos
   for f in /etc/yum.repos.d/*.repo; do
       rpm -qf "$f" >/dev/null 2>&1 || cp "$f" ~/dnf-repos/
   done
   ```

   `~/.dnf-baseline.txt` lists what a fresh box has (step 3 writes it). Before the first rebuild it is empty, so the saved list holds every package, which still works, it's just long.

2. On the host, rebuild: `./silverblue/assemble.sh --replace`
3. In each box, re-run `~/dotfiles/install.sh`, then record the new baseline and put your repos and packages back, in this order:

   ```sh
   dnf repoquery --userinstalled --queryformat '%{name}\n' | sort > ~/.dnf-baseline.txt
   sudo cp -r ~/dnf-repos/. /etc/yum.repos.d/
   sudo dnf install --skip-unavailable $(cat ~/dnf-packages.txt)
   ```

The baseline has to be written before the reinstall, or your own packages become part of it and the next save misses them. If `~/dnf-packages.txt` is empty there is nothing to reinstall. Repos that came from a release RPM (RPM Fusion) are not copied: re-run their install command before the `dnf install`. A package whose repo has nothing for the new release yet is skipped.

Anything installed into the home (rustup, `cargo install`, uv, mason) needs none of this. For a package you want on every machine, add it to the box's `additional_packages` in `distrobox.ini` instead.

Toolchains (rustup, Node, uv...) go in `dev`, not `main`, and projects go in `~/Dev`. The `.local` files and shell history are per home, so `dev` has its own. `dev`'s separate home is about clutter, not security, since the real home is still mounted in it.

**Heads up:** host git uses the same `.gitconfig`, which pages through delta, and delta only exists in the boxes. To make git work from a plain host terminal, add this to the host's `~/.bashrc`:

```bash
if [ -z "${CONTAINER_ID:-}" ] && ! command -v delta >/dev/null 2>&1; then
    git() { command git -c core.pager=less -c interactive.diffFilter=cat "$@"; }
fi
```

## Doing it by hand

The script only knows macOS, Fedora and Debian/Ubuntu (and their derivatives, but not RHEL). On anything else, install these first: stow, git, neovim (0.12+), node, ripgrep, fd, tree-sitter CLI (0.26.1+), gh, python3, starship, zsh (plus zsh-autosuggestions and zsh-syntax-highlighting), and a C compiler.

Then stow whatever you want (this also works for just grabbing a few configs):

```sh
cd ~/dotfiles
stow shell starship nvim gitconfig gitignore
stow ghostty   # mac only
stow dux       # linux only
```

`stow -D <package>` removes one again.

## Updating

```sh
cd ~/dotfiles && git pull && ./install.sh
```

The configs are symlinks, so most changes apply right after the pull. `exec zsh` to reload the shell.

## Stuff I'll forget

- `.zprofile` exists so login shells and IDEs (which never read `.zshrc`) still get PATH.
- `~/.gitconfig.local` gets a credential helper: `osxkeychain` on Mac, `libsecret` on Linux if it's installed, `cache` otherwise.
- If delta can't be installed, the pager falls back to `less` in `~/.gitconfig.local`.
- SSH signing needs Git 2.34+. The installer never makes keys or turns signing off.
- If `<file>.bak` already exists, the backup gets a number instead (`<file>.bak.1`). Package installs are never rolled back.

## Tests

```sh
bash tests/install_test.sh
/bin/bash tests/install_test.sh   # on macOS, checks it still works on Bash 3.2
```

They run in throwaway home dirs with a fake SSH agent, so they won't touch the real setup. The Silverblue and distrobox paths are tested with stubs, so they run on any machine.

GitHub also runs them on every push and once a week, plus a real install in fresh Fedora, Debian and Ubuntu containers (`tests/real_install.sh`, not meant to be run by hand).
