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
      Open SSH on non-tailnet interfaces: a way back in on a home LAN if
      Tailscale breaks. Leave off on a public VPS.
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
      # No auth key here: `nix run .#install` logs in from the installer and
      # leaves tailscaled's state on the new disk, so the box comes up already
      # on the tailnet. These are reapplied on every boot.
      extraSetFlags = [
        "--ssh"
        "--hostname=${config.networking.hostName}"
        "--operator=${user}" # lets t3 configure `tailscale serve` without root
      ];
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
    programs.zsh = {
      enable = true;
      enableGlobalCompInit = false; # oh-my-zsh runs compinit itself
    };

    users.users.${user} = {
      isNormalUser = true;
      uid = 1000; # the installer creates /home/jon before this user exists
      # No password here: the installer asks for one and it lives in
      # /etc/shadow (users.mutableUsers), for console login only.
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
      users.${user}.imports = [
        ../home
        ../home/linux.nix
      ];
    };

    system.stateVersion = "26.05";
  };
}
