# Everything that is the same on every host. Host files only describe the
# hypervisor and the disk device.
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
  options.devbox.configName = lib.mkOption {
    type = lib.types.str;
    example = "desktop";
    description = ''
      This host's attribute in the flake's nixosConfigurations. Set by
      flake.nix. Needed because every host's hostname is `devbox`, so
      nixos-rebuild/nh can't pick the config from the hostname.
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
    };
    nixpkgs.config.allowUnfree = true;

    # `nh os switch` (no arguments) rebuilds this host from the live checkout.
    # nh also replaces nix.gc: it prunes old generations, then collects.
    programs.nh = {
      enable = true;
      flake = "/home/${user}/repos/dotfiles";
      clean = {
        enable = true;
        dates = "weekly";
        extraArgs = "--keep-since 14d --keep 5";
      };
    };
    environment.variables.NH_OS_FLAKE = "/home/${user}/repos/dotfiles#${config.devbox.configName}";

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

    # Reachable only over the tailnet (tailscale0 is trusted above). If
    # Tailscale breaks, log in at the VM console with jon's password.
    services.openssh = {
      enable = true;
      openFirewall = false;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "prohibit-password";
      };
    };

    # SSH passes the client's TERM through; Ghostty's (xterm-ghostty) isn't in
    # ncurses' database, and without it zsh's line editor breaks.
    environment.systemPackages = [ pkgs.ghostty.terminfo ];

    # ── User ────────────────────────────────────────────────────────────────
    programs.zsh = {
      enable = true;
      enableGlobalCompInit = false; # Home Manager's zsh runs compinit itself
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
