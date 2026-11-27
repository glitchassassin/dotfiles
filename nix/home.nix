# User environment. Reuses the same nvim/tmux/p10k/git files as install.sh by
# symlinking them from a live checkout of this repo, so edits made on the
# devbox show up in `git status` and lazy.nvim can write lazy-lock.json.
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
    agents.codex
    agents.antigravity-cli # `agy`
    # t3 finds the agents above on PATH, so skip its bundled copies.
    (agents.t3code.override { providerPackages = [ ]; })

    # Languages
    python315 # newest CPython release; nixpkgs' `python3` lags a version
    uv
    nodejs_latest # newest Node release line (26 today; moves to 27 when it ships)
    pnpm

    # Editor + CLI tools from install.sh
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
    gcc # nvim-treesitter compiles parsers
    gnumake
    man-pages
  ];

  home.sessionVariables = {
    EDITOR = "nvim";
  };

  # ── zsh: mirrors ../.zshrc (oh-my-zsh + powerlevel10k) ────────────────────
  programs.zsh = {
    enable = true;
    oh-my-zsh = {
      enable = true;
      plugins = [ "git" ];
    };
    initContent = lib.mkMerge [
      (lib.mkBefore ''
        if [[ -r "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh" ]]; then
          source "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh"
        fi
      '')
      ''
        source ${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/powerlevel10k.zsh-theme
        [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh
      ''
    ];
    shellAliases.tmux = "tmux -2";
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true; # per-project `use flake`
  };

  # ── Config files shared with install.sh ───────────────────────────────────
  home.file.".p10k.zsh".source = link ".p10k.zsh";
  home.file.".gitconfig".source = link ".gitconfig";
  xdg.configFile."nvim".source = link "nvim";
  xdg.configFile."tmux".source = link "tmux";
  xdg.configFile."lazygit/config.yml".text = "";

  # Clone the repo the links above point at, plus tpm (like install.sh does).
  # Non-fatal so a boot without network doesn't fail activation.
  home.activation.cloneDotfiles = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    export PATH=${lib.makeBinPath [ pkgs.git pkgs.openssh ]}:$PATH
    if [ ! -d ${dotfiles}/.git ]; then
      run mkdir -p "$(dirname ${dotfiles})"
      run git clone https://github.com/glitchassassin/dotfiles.git ${dotfiles} \
        && run git -C ${dotfiles} remote set-url --push origin git@github.com:glitchassassin/dotfiles.git \
        || warnEcho "Couldn't clone dotfiles; nvim/tmux/p10k links stay dangling until it's cloned."
    fi
    if [ ! -d $HOME/.tmux/plugins/tpm ]; then
      run git clone https://github.com/tmux-plugins/tpm $HOME/.tmux/plugins/tpm \
        || warnEcho "Couldn't clone tpm."
    fi
  '';

  # ── T3 Code server ────────────────────────────────────────────────────────
  # Listens on LAN + Tailscale addresses; the firewall only trusts tailscale0,
  # so in practice it's reachable from the tailnet only. Pair with `t3 pair`.
  systemd.user.services.t3code = {
    Unit = {
      Description = "T3 Code server";
      After = [ "network-online.target" ];
    };
    Service = {
      ExecStart = "${config.home.profileDirectory}/bin/t3 serve --lan";
      Restart = "on-failure";
      RestartSec = 5;
      # User services get a bare PATH; give t3 (and the agents it spawns) the
      # same tools as a login shell.
      Environment = [
        "PATH=/run/wrappers/bin:${config.home.profileDirectory}/bin:/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin"
      ];
    };
    Install.WantedBy = [ "default.target" ];
  };
}
