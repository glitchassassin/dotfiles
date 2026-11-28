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
  pkgs,
  ...
}:
let
  home = config.home.homeDirectory;
in
{
  home.username = "jon";
  home.homeDirectory = "/Users/jon";

  home.sessionVariables = {
    ANDROID_HOME = "${home}/Library/Android/sdk";
    # Android Studio's bundled JDK. Homebrew's openjdk is only there for
    # maestro, which finds it itself.
    JAVA_HOME = "/Applications/Android Studio.app/Contents/jbr/Contents/Home";
    PNPM_HOME = "${home}/Library/pnpm"; # where `pnpm add -g` installs
    BUN_INSTALL = "${home}/.bun";
    NVM_DIR = "${home}/.nvm";
  };

  programs.zsh = {
    # Login shells: Homebrew. The Nix profile is added after this (from
    # /etc/zshrc), so Nix's tools win over Homebrew's.
    profileExtra = lib.mkBefore ''
      [[ ! -x /opt/homebrew/bin/brew ]] || eval "$(/opt/homebrew/bin/brew shellenv)"
    '';

    # Every shell, scripts included: PATH entries set up by installer scripts.
    envExtra = lib.mkBefore ''
      [[ ! -f ~/.cargo/env ]] || . ~/.cargo/env
      [[ ! -f ~/.config/vite-plus/env ]] || . ~/.config/vite-plus/env
    '';

    shellAliases.dev-update = "docker pull glitchassassin/devcontainer:python_3_12";

    # After aliases (1100), before ~/.zshrc.local (1500).
    initContent = lib.mkOrder 1400 ''
      unset DOCKER_HOST # carried over from the pre-Nix ~/.zshrc

      # User-installed tools first, then Nix and Homebrew; Android SDK tools,
      # LM Studio and the Antigravity app's CLI last (Nix provides `agy`).
      typeset -U path
      path=(
        $BUN_INSTALL/bin $PNPM_HOME $JAVA_HOME/bin /usr/local/bin ~/.local/bin
        $path
        $ANDROID_HOME/emulator $ANDROID_HOME/platform-tools
        ~/.lmstudio/bin ~/.antigravity/antigravity/bin
      )

      # Completions (oh-my-zsh has already run compinit). Vite+'s env file is
      # sourced again here because it only sets up completion once compdef
      # exists.
      [[ ! -f ~/.bun/_bun ]] || source ~/.bun/_bun
      (( ! ''${+commands[entire]} )) || source <(entire completion zsh)
      [[ ! -f ~/.config/vite-plus/env ]] || . ~/.config/vite-plus/env

      # ── Node ──────────────────────────────────────────────────────────
      # Nix's Node is the default. In a repo with an .nvmrc, .node-version or
      # a nodejs line in .tool-versions, cd switches to the pinned version
      # through Homebrew's nvm, and leaving switches back. nvm is only loaded
      # the first time it's needed. `npm i -g` can't write to the Nix store:
      # use `pnpm add -g` or npx.
      if [[ -f /opt/homebrew/opt/nvm/nvm.sh ]]; then
        _nvm_load() {
          unfunction nvm _nvm_load
          source /opt/homebrew/opt/nvm/nvm.sh --no-use
          source /opt/homebrew/opt/nvm/etc/bash_completion.d/nvm
        }
        nvm() { _nvm_load && nvm "$@"; }

        # Prints the Node version pinned for $PWD, searching up to /.
        _node_pin() {
          local dir=$PWD v
          while :; do
            v=
            if [[ -f $dir/.nvmrc ]]; then v=$(<$dir/.nvmrc)
            elif [[ -f $dir/.node-version ]]; then v=$(<$dir/.node-version)
            elif [[ -f $dir/.tool-versions ]]; then
              v=$(${lib.getExe pkgs.gawk} '$1 == "nodejs" { print $2; exit }' $dir/.tool-versions)
            fi
            v=''${v//[[:space:]]/}
            [[ -n $v ]] && { print -r -- $v; return 0; }
            [[ $dir == / ]] && return 1
            dir=''${dir:h}
          done
        }

        _node_pin_switch() {
          local want
          if want=$(_node_pin); then
            [[ $want == ''${_node_pinned:-} ]] && return
            _node_pinned=$want
            (( ! ''${+functions[_nvm_load]} )) || _nvm_load
            if ! nvm use --silent "$want" 2>/dev/null; then
              nvm deactivate --silent >/dev/null # don't keep the last repo's node
              print -u2 "This repo pins Node $want; using $(node --version) for now." \
                "Get it with: nvm install $want"
            fi
          elif [[ -n ''${_node_pinned:-} ]]; then
            _node_pinned=
            nvm deactivate --silent >/dev/null # back to Nix's node
          fi
        }
        autoload -Uz add-zsh-hook
        add-zsh-hook chpwd _node_pin_switch
        _node_pin_switch
      fi

      # ── Helpers ───────────────────────────────────────────────────────
      # herdr panes need maki to think it's in kitty.
      maki() {
        if [[ ''${HERDR_ENV:-} == 1 ]]; then
          TERM_PROGRAM=kitty command maki "$@"
        else
          command maki "$@"
        fi
      }

      # Run the devcontainer image on a directory, with colima's SSH agent.
      dev() {
        local target=''${1:-.} dir auth_sock
        if [[ ! -d $target ]]; then
          print -u2 "dev: directory not found: $target"
          return 1
        fi
        dir=''${target:A}
        auth_sock=$(colima ssh eval 'echo $SSH_AUTH_SOCK')
        docker run --rm -it \
          -v "$auth_sock:$auth_sock" -e SSH_AUTH_SOCK="$auth_sock" \
          -v "$dir:/workspace" -v "$HOME/.codex:/root/.codex" \
          --workdir /workspace \
          glitchassassin/devcontainer:python_3_12
      }
    '';
  };
}
