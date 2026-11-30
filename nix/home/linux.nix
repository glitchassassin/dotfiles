# Home Manager additions for the NixOS devbox.
{
  config,
  pkgs,
  inputs,
  ...
}:
let
  agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  home.packages = with pkgs; [
    # t3 finds the agents from default.nix on PATH, so skip its bundled copies.
    (agents.t3code.override { providerPackages = [ ]; })
    gcc # nvim-treesitter compiles parsers (macOS uses Xcode's clang)
    man-pages
  ];

  programs.zsh.shellAliases.ls = "ls --color=auto";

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
