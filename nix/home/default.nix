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
    gh
    git
    jq
    curl
    wget
    unzip
    gnumake
  ];

  home.sessionVariables.EDITOR = "nvim";

  # ── zsh ───────────────────────────────────────────────────────────────────
  # Home Manager generates ~/.zshrc, ~/.zshenv and ~/.zprofile. Init order in
  # the generated ~/.zshrc (initContent's mkOrder): instant prompt (500),
  # oh-my-zsh (800), powerlevel10k (900), fzf (910), direnv (1000), aliases
  # (1100), then the p10k config and ~/.zshrc.local (1500).
  programs.zsh = {
    enable = true;
    # oh-my-zsh runs compinit, so Home Manager skips its own; NixOS's global
    # one is off too (programs.zsh.enableGlobalCompInit in devbox.nix).
    oh-my-zsh = {
      enable = true;
      plugins = [ "git" ];
    };
    plugins = [
      {
        name = "powerlevel10k";
        src = pkgs.zsh-powerlevel10k;
        file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
      }
    ];
    shellAliases.tmux = "tmux -2";
    # Home Manager sets history options after oh-my-zsh, so restate
    # oh-my-zsh's (timestamps, 50k lines in memory) instead of HM's defaults.
    history = {
      size = 50000;
      save = 10000;
      extended = true;
      expireDuplicatesFirst = true;
    };

    initContent = lib.mkMerge [
      (lib.mkOrder 500 ''
        # direnv's output has to come before p10k's instant prompt.
        emulate zsh -c "$(${lib.getExe config.programs.direnv.package} export zsh)"

        # Powerlevel10k instant prompt. Should stay close to the top.
        if [[ -r "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh" ]]; then
          source "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh"
        fi
      '')
      (lib.mkOrder 1500 ''
        [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

        # Machine-specific config (not in git)
        [[ ! -f ~/.zshrc.local ]] || source ~/.zshrc.local
      '')
    ];
    # Home Manager owns ~/.zshenv and ~/.zprofile too; these are their local
    # counterparts.
    envExtra = "[[ ! -f ~/.zshenv.local ]] || source ~/.zshenv.local";
    profileExtra = "[[ ! -f ~/.zprofile.local ]] || source ~/.zprofile.local";
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true; # per-project `use flake`
  };

  # ── Dotfiles from this repo (config/) ─────────────────────────────────────
  home.file.".p10k.zsh".source = link "config/zsh/p10k.zsh";
  xdg.configFile."git/config".source = link "config/git/config";
  xdg.configFile."git/ignore".source = link "config/git/ignore";
  xdg.configFile."nvim".source = link "config/nvim";
  xdg.configFile."tmux".source = link "config/tmux";

  # tmux plugins from nixpkgs, loaded by the last line of config/tmux/tmux.conf.
  # A separate generated file (rather than programs.tmux, which would generate
  # tmux.conf itself) keeps tmux.conf a plain, live-linked file.
  xdg.dataFile."tmux/plugins.conf".text = lib.concatMapStrings (plugin: "run-shell ${plugin.rtp}\n") (
    with pkgs.tmuxPlugins;
    [
      sensible
      vim-tmux-navigator
      yank
    ]
  );

  # Clone the repo the links above point at, if it's missing. Non-fatal so a boot without network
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
  '';
}
