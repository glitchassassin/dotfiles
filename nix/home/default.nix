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
  # Workaround for upstream nixpkgs Darwin Clang 23 failure in romkatv_libgit2
  # (used by gitstatus -> zsh-powerlevel10k): -Wincompatible-pointer-types in
  # src/config_file.c. Remove once nixpkgs fixes gitstatus on Darwin.
  powerlevel10k =
    if pkgs.stdenv.hostPlatform.isDarwin then
      pkgs.zsh-powerlevel10k.override {
        gitstatus = pkgs.gitstatus.overrideAttrs (old: {
          buildInputs = map (
            p:
            if (p.pname or "") == "romkatv_libgit2" then
              p.overrideAttrs (l: {
                env = (l.env or { }) // {
                  NIX_CFLAGS_COMPILE = "${l.env.NIX_CFLAGS_COMPILE or ""} -Wno-error=incompatible-pointer-types";
                };
              })
            else
              p
          ) old.buildInputs;
        });
      }
    else
      pkgs.zsh-powerlevel10k;
in
{
  home.stateVersion = "26.05";

  home.packages = with pkgs; [
    # Coding agents (llm-agents.nix tracks upstream releases daily)
    agents.claude-code
    agents.codex
    agents.antigravity-cli # `agy`
    # t3 finds the agents above on PATH, so skip its bundled copies.
    (agents.t3code.override { providerPackages = [ ]; })

    # Languages
    python315 # newest CPython release; nixpkgs' `python3` lags a version
    uv
    nodejs # latest stable release (26 LTS today; avoids pre-releases in nodejs_latest)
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
  # keymap (530), compinit (570), powerlevel10k (900), fzf (910), shell
  # options (950), direnv, the completion and key setup below and, on the
  # Mac, mise (1000), aliases (1100), the Mac's setup in darwin.nix (1400),
  # then the p10k config and ~/.zshrc.local (1500).
  programs.zsh = {
    enable = true;
    # Home Manager runs compinit; NixOS's global one is off
    # (programs.zsh.enableGlobalCompInit in devbox.nix).
    enableCompletion = true;
    # zsh would pick vi mode from EDITOR=nvim.
    defaultKeymap = "emacs";
    setOptions = [ "INTERACTIVE_COMMENTS" ]; # `# comments` in pasted commands
    plugins = [
      {
        name = "powerlevel10k";
        src = powerlevel10k;
        file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
      }
    ];
    # Shared between shells (Home Manager's default), with timestamps.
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
      ''
        # Case-insensitive completion that also matches mid-word, in a menu.
        zstyle ':completion:*' matcher-list 'm:{[:lower:][:upper:]}={[:upper:][:lower:]}' 'r:|=*' 'l:|=* r:|=*'
        zstyle ':completion:*' menu select
        zstyle ':completion:*' list-colors '''

        # Up/Down search history for what's typed so far.
        autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
        zle -N up-line-or-beginning-search
        zle -N down-line-or-beginning-search
        bindkey '^[[A' up-line-or-beginning-search '^[OA' up-line-or-beginning-search
        bindkey '^[[B' down-line-or-beginning-search '^[OB' down-line-or-beginning-search

        # Keys the emacs keymap leaves unbound: Home, End, Delete, Ctrl-arrows.
        bindkey '^[[H' beginning-of-line '^[OH' beginning-of-line '^[[1~' beginning-of-line
        bindkey '^[[F' end-of-line '^[OF' end-of-line '^[[4~' end-of-line
        bindkey '^[[3~' delete-char
        bindkey '^[[1;5C' forward-word '^[[1;5D' backward-word
      ''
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

  # The repo itself isn't cloned here: the installer clones it on the devbox,
  # moving machines copies /home, and on the Mac you switch from the checkout.
  #
  # Machine-local git config. Must exist, or `git config --global` (and
  # `gh auth setup-git`) write into the shared, symlinked config instead.
  home.activation.gitconfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    [ -e $HOME/.gitconfig ] || run touch $HOME/.gitconfig
  '';
}
