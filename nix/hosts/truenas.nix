# TrueNAS VM (KVM under the hood). Give it a VirtIO disk and NIC.
{ modulesPath, ... }:
{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];
  services.qemuGuest.enable = true;
  devbox.disk = "/dev/vda";
  devbox.lanSsh = true;
}
