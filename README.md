# dotfiles

Personal dev environment configuration consolidating neovim, tmux, and shell setup. Intended to be imported by devcontainers for personal tooling.

## Contents

```
dotfiles/
├── nvim/           → ~/.config/nvim   (LazyVim-based neovim config)
├── tmux/           → ~/.config/tmux   (tmux + tokyo-night theme)
├── .zshrc          → ~/.zshrc         (oh-my-zsh + powerlevel10k)
├── .p10k.zsh       → ~/.p10k.zsh      (powerlevel10k prompt config)
├── .gitconfig      → ~/.gitconfig     (git identity)
└── install.sh                         (symlinks + dev tool installation)
```

## Usage

```bash
git clone git@github.com:glitchassassin/dotfiles.git ~/dotfiles
~/dotfiles/install.sh
```

`install.sh` creates symlinks for all config files and installs dev tools (neovim, fzf, lazygit, fd, OpenAI Codex CLI, tmux plugins).

## Stack

- **Shell**: zsh + oh-my-zsh + powerlevel10k (lean 8-color theme)
- **Editor**: neovim via [LazyVim](https://lazyvim.org) with:
  - tokyonight-night colorscheme
  - claudecode.nvim (Claude Code integration)
  - vim-tmux-navigator
  - Language support: Python, TypeScript, JSON, Markdown, YAML
  - OSC52 clipboard (copy-only, for terminal/SSH use)
- **Terminal multiplexer**: tmux with tokyo-night theme + vim-tmux-navigator
- **Tools**: neovim, fzf, lazygit, fd, ripgrep, OpenAI Codex CLI, nvm (Node 20)
