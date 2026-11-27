# dotfiles

Personal dev environment configuration consolidating neovim, tmux, and shell setup. Intended to be imported by devcontainers for personal tooling.

## Contents

```
dotfiles/
├── config/                  the dotfiles, one folder per tool
│   ├── zsh/zshrc        → ~/.zshrc               (oh-my-zsh + powerlevel10k)
│   ├── zsh/p10k.zsh     → ~/.p10k.zsh            (powerlevel10k prompt config)
│   ├── git/config       → ~/.config/git/config   (identity, pull.rebase, gh credentials)
│   ├── git/ignore       → ~/.config/git/ignore   (global gitignore)
│   ├── nvim/            → ~/.config/nvim         (LazyVim-based neovim config)
│   └── tmux/            → ~/.config/tmux         (tmux + tokyo-night theme)
├── nix/                     how machines are built (see below)
├── flake.nix
└── install.sh               symlinks + dev tool installation, for devcontainers
```

## Usage

```bash
git clone git@github.com:glitchassassin/dotfiles.git ~/dotfiles
~/dotfiles/install.sh
```

`install.sh` creates symlinks for all config files and installs dev tools (neovim, fzf, lazygit, fd, Claude Code, tmux plugins).

## NixOS devbox

The same config also builds a NixOS VM, `devbox`, that can run on any of these machines and joins the tailnet:

```
flake.nix                 nixosConfigurations: utm, desktop, nas, vps
nix/
├── modules/devbox.nix    everything shared: user, tailscale, ssh, docker, nix settings
├── modules/disk.nix      one disko layout (boots on BIOS and UEFI)
├── home/default.nix      Home Manager, shared by devbox + Mac: packages, links to the dotfiles here
├── home/linux.nix        devbox only: t3code service, gcc
├── home/darwin.nix       Mac only
└── hosts/                hypervisor bits + disk device only
    ├── hyperv.nix        desktop (Hyper-V Gen2)
    ├── truenas.nix       NAS (TrueNAS VM)
    ├── vps.nix           generic KVM VPS
    └── utm.nix           UTM on the Mac, for testing (aarch64, tailnet name devbox-test)
```

Wherever Home Manager runs (devbox or Mac), the files under `config/` are linked into place, as shown above, from a checkout at `~/repos/dotfiles`. Home Manager clones it if it's missing, and edits show up in `git status` there. These are the same files `install.sh` uses in devcontainers.

- **`zshrc`** sources `~/.config/zsh/nix-env.zsh` if it exists. Home Manager writes that file to point oh-my-zsh and powerlevel10k at the Nix copies; without it, `zshrc` uses `~/.oh-my-zsh` as before.
- **Machine-specific config** goes in files git doesn't track: `~/.zshrc.local` (sourced last) and `~/.gitconfig`. Git reads `~/.gitconfig` after the shared `~/.config/git/config`, and `git config --global` writes there. Home Manager and `install.sh` create it empty if it's missing.

Agent CLIs (Claude Code, Codex, Antigravity `agy`, T3 Code `t3`) come from [llm-agents.nix](https://github.com/numtide/llm-agents.nix), which is updated daily. Python and Node are `python315` and `nodejs_latest` from nixpkgs-unstable. The `Update flake.lock` workflow opens a weekly PR to keep them current. To run it, turn on *Settings → Actions → Allow GitHub Actions to create pull requests*.

### Install

You need Nix on the machine you install from (`curl -fsSL https://install.determinate.systems/nix | sh -s -- install`).

1. **Create the VM.**
   - **Desktop (Hyper-V):** Generation 2, Secure Boot **off**, 4+ GB RAM, 64+ GB disk, Default Switch. Boot the [NixOS minimal ISO](https://nixos.org/download/#nixos-iso) (x86_64).
   - **NAS (TrueNAS):** VirtIO disk and NIC, UEFI. Boot the same x86_64 ISO.
   - **VPS:** Any KVM provider. No ISO needed: nixos-anywhere replaces whatever image the provider installed. Check the disk name with `lsblk` and fix `nix/hosts/vps.nix` if it isn't `/dev/sda`.
   - **UTM:** QEMU backend, aarch64 ISO.

   In the ISO, run `passwd` to set a temporary root password and note the IP (`ip a`).
2. **Make a Tailscale auth key** in the admin console, tagged (e.g. `tag:devbox`) and pre-approved. Tagged nodes don't hit key expiry.
3. **Install** from this repo, putting the auth key onto the new disk without committing it:

   ```bash
   extra=$(mktemp -d)
   install -d -m 700 "$extra/var/lib/devbox"
   install -m 600 /dev/stdin "$extra/var/lib/devbox/tailscale-authkey" <<< 'tskey-auth-...'

   nix run github:nix-community/nixos-anywhere -- \
     --flake .#desktop --build-on remote --extra-files "$extra" root@<vm-ip>

   rm -rf "$extra"
   ```

   This **erases** the disk named in the host file. `--build-on remote` builds on the target, so a Mac works as the install machine.
4. **Sign in** once the box is up: `ssh jon@devbox` (over the tailnet), then `gh auth login`, `claude auth login`, `codex login`, `agy` and `t3 pair`. In tmux, press `prefix + I` to install the tmux plugins.

### Update

On the box: `sudo nixos-rebuild switch --flake ~/repos/dotfiles#desktop` (use the host's name).

From another machine: `nixos-rebuild switch --flake .#desktop --target-host jon@devbox --build-host jon@devbox --sudo`.

### Mac

1. Install Nix (see above).
2. Move Mac-only lines from `~/.zshrc` into `~/.zshrc.local`, and cut `~/.gitconfig` down to Mac-only settings like the VS Code difftool. Identity, `pull.rebase` and the gh credential helper now come from the shared config.
3. Switch:

   ```bash
   nix run home-manager -- switch --flake ~/repos/dotfiles#jon@macbook -b backup
   ```

   `-b backup` renames any existing files Home Manager would replace (e.g. `~/.zshrc` → `~/.zshrc.backup`, and the existing `~/.config/git/ignore`) instead of refusing to run. After that, use `home-manager switch --flake ~/repos/dotfiles#jon@macbook`.

Tools installed both through Homebrew and through Nix: whichever comes first in `PATH` wins, so `brew uninstall` the duplicates (neovim, tmux, lazygit, fd, ripgrep, fzf, gh, python@3.15, and the codex cask) once the Nix versions work.

### Move to another machine

The OS is fully described by the flake. Only `/home` holds state.

1. Install on the new machine (steps above). While both are running, the new node joins the tailnet as `devbox-1`.
2. Copy your files: `rsync -aHAX --info=progress2 jon@devbox:/home/jon/ /home/jon/`. Run this on the new box, using the old box's tailnet IP if the name is ambiguous.
3. Remove the old node in the Tailscale admin console, then rename the new one `devbox`.

## Stack

- **Shell**: zsh + oh-my-zsh + powerlevel10k (lean 8-color theme)
- **Editor**: neovim via [LazyVim](https://lazyvim.org) with:
  - tokyonight-night colorscheme
  - claudecode.nvim (Claude Code integration)
  - vim-tmux-navigator
  - Language support: Python, TypeScript, JSON, Markdown, YAML
  - OSC52 clipboard (copy-only, for terminal/SSH use)
- **Terminal multiplexer**: tmux with tokyo-night theme + vim-tmux-navigator
- **Tools**: neovim, fzf, lazygit, fd, ripgrep, Claude Code
