# Home Manager config shared by every machine (NixOS devbox and macOS).
#
# The dotfiles themselves (everything under config/) are symlinked from a live
# checkout of this repo rather than copied into the Nix store, so edits show
# up in `git status` without a rebuild and lazy.nvim can write lazy-lock.json.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  dotfiles = "${config.home.homeDirectory}/repos/dotfiles";
  link = path: config.lib.file.mkOutOfStoreSymlink "${dotfiles}/${path}";
  agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  home.stateVersion = "26.05";

  home.packages = with pkgs; [
    # Coding agents (llm-agents.nix tracks upstream releases daily)
    agents.claude-code
    # Codex from nixpkgs: a few days behind, but llm-agents' build keeps its
    # 2.2 GiB Rust vendor dir as a runtime dependency (paths embedded in the
    # binary). Switch back to agents.codex once that's fixed:
    # https://github.com/numtide/llm-agents.nix/issues/12753
    codex
    agents.antigravity-cli # `agy`

    # Languages
    python315 # newest CPython release; nixpkgs' `python3` lags a version
    uv
    nodejs_latest # newest Node release line (26 today; moves to 27 when it ships)
    pnpm

    # Editor + CLI tools
    neovim
    tmux
    lazygit
    fd
    ripgrep
    fzf
    gh
    git
    jq
    curl
    wget
    unzip
    gnumake
  ];

  home.sessionVariables.EDITOR = "nvim";

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true; # per-project `use flake`; hooked up in .zshrc
  };

  # ── Dotfiles from this repo (config/) ─────────────────────────────────────
  home.file.".zshrc".source = link "config/zsh/zshrc";
  home.file.".p10k.zsh".source = link "config/zsh/p10k.zsh";
  xdg.configFile."git/config".source = link "config/git/config";
  xdg.configFile."git/ignore".source = link "config/git/ignore";
  xdg.configFile."nvim".source = link "config/nvim";
  xdg.configFile."tmux".source = link "config/tmux";

  # Sourced by config/zsh/zshrc, which can't contain Nix store paths itself.
  xdg.configFile."zsh/nix-env.zsh".text = ''
    export DOTFILES_OMZ=${pkgs.oh-my-zsh}/share/oh-my-zsh
    export DOTFILES_P10K=${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/powerlevel10k.zsh-theme
    source ${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh
  '';

  # Clone the repo the links above point at, plus tpm.
  # Both are skipped if already present. Non-fatal so a boot without network
  # doesn't fail activation.
  home.activation.cloneDotfiles = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    export PATH=${
      lib.makeBinPath [
        pkgs.git
        pkgs.openssh
      ]
    }:$PATH
    if [ ! -d ${dotfiles}/.git ]; then
      run mkdir -p "$(dirname ${dotfiles})"
      run git clone https://github.com/glitchassassin/dotfiles.git ${dotfiles} \
        && run git -C ${dotfiles} remote set-url --push origin git@github.com:glitchassassin/dotfiles.git \
        || warnEcho "Couldn't clone dotfiles; zsh/nvim/tmux links stay dangling until it's cloned."
    fi
    # Machine-local git config. Must exist, or `git config --global` (and
    # `gh auth setup-git`) write into the shared, symlinked config instead.
    [ -e $HOME/.gitconfig ] || run touch $HOME/.gitconfig
    if [ ! -d $HOME/.tmux/plugins/tpm ]; then
      run git clone https://github.com/tmux-plugins/tpm $HOME/.tmux/plugins/tpm \
        || warnEcho "Couldn't clone tpm."
    fi
  '';
}
