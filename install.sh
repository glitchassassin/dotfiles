#!/usr/bin/env bash
# install.sh — set up dotfiles and install dev tools
# Supports Debian/Ubuntu (apt), Alpine (apk), and RHEL/Fedora (yum/dnf)

set -ex

DOTFILES="$(cd "$(dirname "$0")" && pwd)"

echo "Installing dotfiles from $DOTFILES..."

# ── Privilege escalation ──────────────────────────────────────────────────────
# Use sudo when available; fall back to plain execution when already root.

if command -v sudo &>/dev/null; then
  SUDO="sudo"
else
  SUDO=""
fi

# ── System packages ───────────────────────────────────────────────────────────

if command -v apt-get &>/dev/null; then
  $SUDO apt-get update
  $SUDO apt-get install -y zsh curl git man-db tmux ripgrep
elif command -v apk &>/dev/null; then
  $SUDO apk add --no-cache zsh curl git mandoc man-pages tmux ripgrep
elif command -v yum &>/dev/null; then
  $SUDO yum install -y zsh curl git man-db tmux ripgrep
else
  echo "Warning: no supported package manager found; skipping system packages" >&2
fi

$SUDO chsh -s "$(which zsh)" "$USER"

# ── oh-my-zsh + powerlevel10k ─────────────────────────────────────────────────

if [ ! -d "$HOME/.oh-my-zsh" ]; then
  KEEP_ZSHRC="yes" CHSH="no" RUNZSH="no" \
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
fi

if [ ! -d "$HOME/.oh-my-zsh/custom/themes/powerlevel10k" ]; then
  git clone --depth=1 https://github.com/romkatv/powerlevel10k.git \
    "$HOME/.oh-my-zsh/custom/themes/powerlevel10k"
fi

# ── Symlinks ─────────────────────────────────────────────────────────────────

mkdir -p ~/.config/git

ln -sf "$DOTFILES/config/zsh/zshrc" ~/.zshrc
ln -sf "$DOTFILES/config/zsh/p10k.zsh" ~/.p10k.zsh
ln -sf "$DOTFILES/config/git/config" ~/.config/git/config
ln -sf "$DOTFILES/config/git/ignore" ~/.config/git/ignore
ln -sfn "$DOTFILES/config/nvim" ~/.config/nvim
ln -sfn "$DOTFILES/config/tmux" ~/.config/tmux

# ~/.gitconfig is for this machine only. It must exist as a real file, or
# `git config --global` writes into the shared config above instead.
[ -L ~/.gitconfig ] && rm ~/.gitconfig  # link from an older install.sh
touch ~/.gitconfig

# ── Arch detection ────────────────────────────────────────────────────────────

ARCH=$(uname -m)
case "$ARCH" in
  x86_64)
    NVIMEXT="x86_64"
    FDEXT_DEB="amd64"
    FDARCH="x86_64"
    ;;
  aarch64|arm64)
    NVIMEXT="arm64"
    FDEXT_DEB="arm64"
    FDARCH="aarch64"
    ;;
  *)
    echo "Unsupported architecture: $ARCH" >&2
    exit 1
    ;;
esac

# ── Dev tools ─────────────────────────────────────────────────────────────────

cd /tmp/

# Neovim — Alpine's package repo has neovim; glibc release binary for apt/yum
if command -v apk &>/dev/null; then
  $SUDO apk add neovim
else
  curl -LO "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${NVIMEXT}.tar.gz"
  $SUDO rm -rf /opt/nvim
  $SUDO tar -C /opt -xzf "nvim-linux-${NVIMEXT}.tar.gz"
  $SUDO ln -sf "/opt/nvim-linux-${NVIMEXT}/bin/nvim" /usr/local/bin/nvim
fi

# fzf — use --no-update-rc since .zshrc sources ~/.fzf.zsh directly
git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
~/.fzf/install --key-bindings --completion --no-update-rc

# lazygit (statically linked Go binary, works on glibc and musl)
LAZYGIT_VERSION=$(curl -s "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" | grep -Po '"tag_name": "v\K[^"]*')
curl -Lo lazygit.tar.gz "https://github.com/jesseduffield/lazygit/releases/latest/download/lazygit_${LAZYGIT_VERSION}_Linux_${NVIMEXT}.tar.gz"
tar xf lazygit.tar.gz lazygit
$SUDO install lazygit /usr/local/bin
mkdir -p ~/.config/lazygit/
touch ~/.config/lazygit/config.yml

# fd
FD_VERSION=$(curl -s "https://api.github.com/repos/sharkdp/fd/releases/latest" | grep -Po '"tag_name": "v\K[^"]*')
if command -v apt-get &>/dev/null; then
  curl -Lo fd.deb "https://github.com/sharkdp/fd/releases/download/v${FD_VERSION}/fd_${FD_VERSION}_${FDEXT_DEB}.deb"
  $SUDO dpkg -i fd.deb
elif command -v apk &>/dev/null; then
  $SUDO apk add fd
else
  # tar.gz fallback — detect musl vs glibc
  if ldd --version 2>&1 | grep -iq musl; then
    FDLIBC="musl"
  else
    FDLIBC="gnu"
  fi
  curl -Lo fd.tar.gz "https://github.com/sharkdp/fd/releases/download/v${FD_VERSION}/fd-v${FD_VERSION}-${FDARCH}-unknown-linux-${FDLIBC}.tar.gz"
  tar xf fd.tar.gz
  $SUDO install "fd-v${FD_VERSION}-${FDARCH}-unknown-linux-${FDLIBC}/fd" /usr/local/bin/fd
fi

# Claude Code
curl -fsSL https://claude.ai/install.sh | bash

# GitHub SSH host key
mkdir -p ~/.ssh
ssh-keyscan github.com >> ~/.ssh/known_hosts

# tmux plugin manager + plugins
if [ ! -d ~/.tmux/plugins/tpm ]; then
  git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
fi
~/.tmux/plugins/tpm/bin/install_plugins

# git safe directory for container workspaces
git config --global --add safe.directory /workspace

# Pre-install neovim plugins
nvim --headless -c "Lazy! sync" -c "sleep 45" -c "qa"

echo "Done!"
