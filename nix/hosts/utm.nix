# UTM on the Mac (QEMU backend, aarch64) for trying changes before deploying.
{ lib, modulesPath, ... }:
{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];
  services.qemuGuest.enable = true;
  devbox.disk = "/dev/vda";
  devbox.lanSsh = true;

  # A different tailnet name so it can run alongside the real devbox.
  networking.hostName = "devbox-test";

  # GRUB's BIOS path doesn't exist on aarch64; boot straight from the ESP.
  boot.loader.grub.enable = false;
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
}
