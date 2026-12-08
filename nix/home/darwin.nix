# Home Manager additions for the MacBook (standalone Home Manager).
#
# Shell setup for tools installed outside Nix (Homebrew, Android Studio,
# installer scripts). Each line checks that its tool exists, so a missing one
# is skipped rather than breaking the shell. ~/.zshrc.local, ~/.zshenv.local
# and ~/.zprofile.local still load afterwards for experiments, and for
# installers that want to append to a shell rc file (Home Manager's are
# read-only).
{
  config,
  lib,
  ...
}:
let
  home = config.home.homeDirectory;
in
{
  home.username = "jon";
  home.homeDirectory = "/Users/jon";

  programs.home-manager.enable = true;

  home.sessionVariables = {
    ANDROID_HOME = "${home}/Library/Android/sdk";
    # Android Studio's bundled JDK. Homebrew's openjdk is only there for
    # maestro, which finds it itself.
    JAVA_HOME = "/Applications/Android Studio.app/Contents/jbr/Contents/Home";
    PNPM_HOME = "${home}/Library/pnpm"; # where `pnpm add -g` installs
    BUN_INSTALL = "${home}/.bun";
    CLICOLOR = "1"; # coloured ls
  };

  programs.zsh = {
    # Login shells: Homebrew. The Nix profile is added after this (from
    # /etc/zshrc), so Nix's tools win over Homebrew's.
    profileExtra = lib.mkBefore ''
      [[ ! -x /opt/homebrew/bin/brew ]] || eval "$(/opt/homebrew/bin/brew shellenv)"
    '';

    # Every shell, scripts included: PATH entries set up by installer scripts
    # (rustup's cargo, and Vite+'s vp, which T3 Code's builds run through).
    envExtra = lib.mkBefore ''
      [[ ! -f ~/.cargo/env ]] || . ~/.cargo/env
      [[ ! -f ~/.config/vite-plus/env ]] || . ~/.config/vite-plus/env
    '';

    # After aliases (1100), before ~/.zshrc.local (1500).
    initContent = lib.mkOrder 1400 ''
      # User-installed tools first, then Nix and Homebrew; Android SDK tools,
      # LM Studio and the Antigravity app's CLI last (Nix provides `agy`).
      typeset -U path
      path=(
        $BUN_INSTALL/bin $PNPM_HOME $JAVA_HOME/bin /usr/local/bin ~/.local/bin
        $path
        $ANDROID_HOME/emulator $ANDROID_HOME/platform-tools
        ~/.lmstudio/bin ~/.antigravity/antigravity/bin
      )

      # Completions (compinit has already run). Vite+'s env file is
      # sourced again here because it only sets up completion once compdef
      # exists.
      [[ ! -f ~/.bun/_bun ]] || source ~/.bun/_bun
      (( ! ''${+commands[entire]} )) || source <(entire completion zsh)
      [[ ! -f ~/.config/vite-plus/env ]] || . ~/.config/vite-plus/env
    '';
  };

  # Per-repo Node versions. Nix's Node is the default; in a repo with an
  # .nvmrc, .node-version, .tool-versions or mise.toml, mise puts the pinned
  # Node first in PATH (`mise install` fetches it) and takes it out again
  # when you leave. Only Node: Python pins are left to uv.
  programs.mise = {
    enable = true;
    enableZshIntegration = true;
    globalConfig.settings = {
      enable_tools = [ "node" ];
      idiomatic_version_file_enable_tools = [ "node" ];
    };
  };
}
