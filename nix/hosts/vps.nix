# Generic KVM VPS. Check the disk name in the provider's rescue system
# (`lsblk`): usually /dev/sda or /dev/vda.
{ modulesPath, ... }:
{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];
  services.qemuGuest.enable = true;
  devbox.disk = "/dev/sda";
  # Public internet: SSH only over the tailnet (Tailscale SSH or tailscale0).
  devbox.lanSsh = false;
}
