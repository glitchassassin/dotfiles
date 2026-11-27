# Shared by the Mac and the NixOS devbox (via Home Manager) and devcontainers
# (via install.sh). Machine-specific setup goes in ~/.zshrc.local.

# direnv's output has to come before p10k's instant prompt.
(( ${+commands[direnv]} )) && emulate zsh -c "$(direnv export zsh)"

# Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# On Nix machines, Home Manager writes this to point at the Nix copies of
# oh-my-zsh and powerlevel10k. Otherwise use install.sh's locations.
[[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/nix-env.zsh" ]] && \
  source "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/nix-env.zsh"

export ZSH="${DOTFILES_OMZ:-$HOME/.oh-my-zsh}"
if [[ -n "$DOTFILES_OMZ" ]]; then
  # The Nix store is read-only: cache elsewhere, and let Nix do updates.
  ZSH_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/oh-my-zsh"
  zstyle ':omz:update' mode disabled
fi
if [[ -n "$DOTFILES_P10K" ]]; then
  ZSH_THEME=""
else
  ZSH_THEME="powerlevel10k/powerlevel10k"
fi

plugins=(git)

source $ZSH/oh-my-zsh.sh

[[ -n "$DOTFILES_P10K" ]] && source "$DOTFILES_P10K"
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

alias tmux='tmux -2'

# fzf: install.sh's copy, or the packaged one
if [[ -f ~/.fzf.zsh ]]; then
  source ~/.fzf.zsh
elif (( ${+commands[fzf]} )); then
  source <(fzf --zsh)
fi

(( ${+commands[direnv]} )) && emulate zsh -c "$(direnv hook zsh)"

# Machine-specific config (not in git)
[[ ! -f ~/.zshrc.local ]] || source ~/.zshrc.local
