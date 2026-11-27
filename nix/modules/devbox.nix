# Everything that is the same on every host. Host files only describe the
# hypervisor, the disk device, and whether SSH is reachable off the tailnet.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  user = "jon";
in
{
  options.devbox.lanSsh = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Open SSH on non-tailnet interfaces. Useful on a home LAN for the first
      install or if Tailscale breaks; leave off on a public VPS.
    '';
  };

  config = {
    networking.hostName = lib.mkDefault "devbox";
    time.timeZone = "America/New_York";
    i18n.defaultLocale = "en_US.UTF-8";

    nix = {
      settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        trusted-users = [ user ]; # lets `nixos-rebuild --target-host` copy closures
        auto-optimise-store = true;
        extra-substituters = [ "https://cache.numtide.com" ];
        extra-trusted-public-keys = [
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ];
      };
      gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 14d";
      };
    };
    nixpkgs.config.allowUnfree = true;

    # ── Networking ──────────────────────────────────────────────────────────
    services.tailscale = {
      enable = true;
      openFirewall = true;
      # Copied onto the disk at install time (see README); never committed.
      # Only used for the first login: after that tailscaled keeps its state.
      authKeyFile = "/var/lib/devbox/tailscale-authkey";
      extraUpFlags = [
        "--ssh"
        "--hostname=${config.networking.hostName}"
      ];
      # Lets t3 configure `tailscale serve` without root.
      extraSetFlags = [ "--operator=${user}" ];
    };

    networking.firewall = {
      enable = true;
      trustedInterfaces = [ "tailscale0" ];
    };

    services.openssh = {
      enable = true;
      openFirewall = config.devbox.lanSsh;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "prohibit-password";
      };
    };

    # ── User ────────────────────────────────────────────────────────────────
    programs.zsh.enable = true;

    users.users.${user} = {
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "docker"
      ];
      shell = pkgs.zsh;
      linger = true; # keeps the t3code user service running without a login
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOrcazdW76ZDV/OmbcGL9+1FYbJ2XJqZT/CE5XlSxN2E"
      ];
    };
    users.users.root.openssh.authorizedKeys.keys =
      config.users.users.${user}.openssh.authorizedKeys.keys;

    # Needed for unattended `nixos-rebuild --target-host --sudo`. The docker
    # group is root-equivalent anyway, so this doesn't widen access much.
    security.sudo.wheelNeedsPassword = false;

    # tmux/tmux.conf sets `default-shell /bin/zsh`, which doesn't exist on NixOS.
    systemd.tmpfiles.rules = [
      "L+ /bin/zsh - - - - ${pkgs.zsh}/bin/zsh"
      "d /var/lib/devbox 0700 root root -"
    ];

    # ── Dev services ────────────────────────────────────────────────────────
    virtualisation.docker = {
      enable = true;
      autoPrune.enable = true;
    };

    # Runs prebuilt Linux binaries (mason LSPs, uv/pip wheels, npx binaries).
    programs.nix-ld.enable = true;

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      extraSpecialArgs = { inherit inputs; };
      users.${user} = import ../home.nix;
    };

    system.stateVersion = "26.05";
  };
}
