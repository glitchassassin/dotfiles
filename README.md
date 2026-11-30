# dotfiles

My dev environment as a Nix flake: one Home Manager config for the MacBook and a portable NixOS VM (`devbox`) that runs on the desktop, the NAS or a VPS and joins the tailnet.

## Contents

```
dotfiles/
├── flake.nix                     outputs: homeConfigurations.jon (the Mac),
│                                          nixosConfigurations.{desktop,nas,vps,utm},
│                                          packages.<linux>.install
├── config/                       the dotfiles, one folder per tool
│   ├── zsh/p10k.zsh          → ~/.p10k.zsh            (powerlevel10k prompt config)
│   ├── git/config            → ~/.config/git/config   (identity, pull.rebase, gh credentials)
│   ├── git/ignore            → ~/.config/git/ignore   (global gitignore)
│   ├── nvim/                 → ~/.config/nvim         (LazyVim-based neovim config)
│   └── tmux/                 → ~/.config/tmux         (tmux, tokyo-night status line)
└── nix/
    ├── install.nix               the installer you run from the NixOS ISO
    ├── home/default.nix          Home Manager, shared: packages, zsh, links to config/
    ├── home/darwin.nix           Mac only
    ├── home/linux.nix            devbox only: t3code service, gcc
    ├── modules/devbox.nix        NixOS: user, tailscale, ssh, docker, nix settings
    ├── modules/disk.nix          one disko layout (boots on BIOS and UEFI)
    └── hosts/                    hypervisor bits + disk device only
        ├── hyperv.nix            desktop (Hyper-V Gen2)
        ├── truenas.nix           NAS (TrueNAS VM)
        ├── vps.nix               generic KVM VPS
        └── utm.nix               UTM on the Mac, for testing (aarch64, tailnet name devbox-test)
```

## How it fits together

- **Live links:** Home Manager links the files under `config/` into place (as shown above) from a checkout at `~/repos/dotfiles` (the devbox installer clones it there). They aren't copied into the Nix store, so edits take effect immediately and show up in `git status`.
- **zsh:** Home Manager's `programs.zsh` generates `~/.zshrc`, `~/.zshenv` and `~/.zprofile` (powerlevel10k with instant prompt, completion, fzf and direnv hooks). Only the prompt config, `config/zsh/p10k.zsh`, is a live link; change anything else in `nix/home/default.nix` and switch.
- **Machine-specific config** goes in files git doesn't track: `~/.zshrc.local` (sourced last), `~/.zshenv.local` and `~/.zprofile.local` (sourced from the generated `~/.zshenv`/`~/.zprofile`), and `~/.gitconfig`. Git reads `~/.gitconfig` after the shared `~/.config/git/config`, and `git config --global` writes there. Home Manager creates it empty if it's missing.
- **Versions:** agent CLIs (Claude Code, Codex, Antigravity `agy`, T3 Code `t3`) come from [llm-agents.nix](https://github.com/numtide/llm-agents.nix), which is updated daily. Python and Node are `python315` and `nodejs_latest` from nixpkgs-unstable. The `Update flake.lock` workflow opens a weekly PR to keep them current. To run it, turn on *Settings → Actions → Allow GitHub Actions to create pull requests*.

## Mac

Standalone Home Manager (no nix-darwin).

1. Install Nix: `curl -fsSL https://install.determinate.systems/nix | sh -s -- install`.
2. Check your current `~/.zshrc`, `~/.zshenv` and `~/.zprofile` against `nix/home/darwin.nix`, which has the Mac's shell setup: Homebrew, the Android SDK and Java, PATH entries for tools installed outside Nix, and per-repo Node versions (mise). Home Manager replaces all three files, so move anything that's missing into `~/.zshrc.local`, `~/.zshenv.local` or `~/.zprofile.local`. Cut `~/.gitconfig` down to settings for this machine only: identity, `pull.rebase` and the gh credential helper come from the shared config.
3. Switch:

   ```bash
   nix run home-manager -- switch --flake ~/repos/dotfiles -b backup
   ```

   `-b backup` renames any existing files Home Manager would replace (e.g. `~/.zshrc` → `~/.zshrc.backup`, likewise `~/.zshenv`, `~/.zprofile` and `~/.config/git/ignore`) instead of refusing to run. After that, use `home-manager switch --flake ~/repos/dotfiles`. It picks `homeConfigurations.jon` from your username.

Tools installed both through Homebrew and through Nix: whichever comes first in `PATH` wins, so `brew uninstall` the duplicates (neovim, tmux, lazygit, fd, ripgrep, fzf, gh and the codex cask) once the Nix versions work. Leave Homebrew's Pythons alone while other formulae need them (`brew uses --installed python@3.15`).

Python and Node on the Mac:

- `python3` and `node` are Nix's. pyenv isn't loaded any more: for a project that pins Python in `.python-version`, `uv sync` and `uv run` fetch that version.
- In a repo with an `.nvmrc`, `.node-version`, a `nodejs` line in `.tool-versions` or a `mise.toml`, `cd` switches to that Node through mise, and back to Nix's when you leave. If the version isn't installed, mise warns that it's missing: run `mise install`. Homebrew's nvm isn't used any more (`brew uninstall nvm`, and `~/.nvm` can go).
- `npm i -g` can't write to Nix's Node: use `pnpm add -g` (installs to `~/Library/pnpm`) or `npx`. It does work inside a repo on a mise-installed Node.

## NixOS devbox

### Install

The install runs inside the VM from the NixOS installer, so nothing needs to reach the VM over the network: the box joins the tailnet itself.

1. **Create the VM** and boot the [NixOS minimal ISO](https://nixos.org/download/#nixos-iso) in it. Give it 8+ GB RAM while installing (the installer runs from RAM) and 64+ GB disk.
   - **Desktop (Hyper-V):** Generation 2, Secure Boot **off**, x86_64 ISO.
   - **NAS (TrueNAS):** VirtIO disk and NIC, UEFI, x86_64 ISO.
   - **VPS:** boot the provider's NixOS ISO (or upload one) and use its web console. Check the disk name with `lsblk` and fix `nix/hosts/vps.nix` if it isn't `/dev/sda`.
   - **Local test (UTM/QEMU on the Mac):** aarch64 ISO, host `utm`.
2. **Run the installer** in the VM's console:

   ```bash
   sudo nix --extra-experimental-features 'nix-command flakes' \
     run github:glitchassassin/dotfiles#install -- desktop
   ```

   Use the host's name (`desktop`, `nas`, `vps`, `utm`), and `github:glitchassassin/dotfiles/<branch>#install` to install from a branch. It asks before erasing the disk named in the host file, installs NixOS, asks for a password for `jon` (console login only; SSH stays key-only), clones this repo into `~/repos/dotfiles`, then prints a QR code: scan it to add the box to your tailnet. To use an auth key instead (e.g. a tagged one), run it with `TS_AUTHKEY=tskey-auth-...` after `sudo`.
3. **Remove the ISO and reboot.** The box comes up on the tailnet as `devbox`. A QR login makes it your own node, so turn off its key expiry in the Tailscale admin console (tagged auth-key nodes don't expire).
4. **Sign in** to everything: `ssh jon@devbox`, then `gh auth login`, `claude auth login`, `codex login`, `agy` and `t3 pair`.

### Update

On the box: `nh os switch` (it shows what changed and runs sudo itself). It builds from `~/repos/dotfiles`, using the host's own config: every host is called `devbox`, so `NH_OS_FLAKE` names it (set from `devbox.configName`). `nh os boot`, `nh os test` and `nh os switch --update` (bump `flake.lock` first) work too. Old generations older than 14 days are pruned weekly by `nh clean`, keeping at least 5.

From another machine: `nixos-rebuild switch --flake .#desktop --target-host jon@devbox --build-host jon@devbox --sudo`.

### Move to another machine

The OS is fully described by the flake. Only `/home` holds state.

1. Install on the new machine (steps above). While both are running, the new node joins the tailnet as `devbox-1`.
2. Copy your files: `rsync -aHAX --info=progress2 jon@devbox:/home/jon/ /home/jon/`. Run this on the new box, using the old box's tailnet IP if the name is ambiguous.
3. Remove the old node in the Tailscale admin console, then rename the new one `devbox`.

## Stack

- **Shell**: zsh + powerlevel10k (lean 8-color theme)
- **Editor**: neovim via [LazyVim](https://lazyvim.org) with:
  - tokyonight-night colorscheme
  - claudecode.nvim (Claude Code integration)
  - vim-tmux-navigator
  - Language support: Python, TypeScript, JSON, Markdown, YAML
  - OSC52 clipboard (copy-only, for terminal/SSH use)
- **Terminal multiplexer**: tmux with a tokyo-night status line; tmux-sensible, vim-tmux-navigator and tmux-yank from nixpkgs
- **Tools**: neovim, fzf, lazygit, fd, ripgrep, Claude Code
