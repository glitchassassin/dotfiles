# Hyper-V Generation 2 VM on the desktop. Turn Secure Boot off in the VM's
# settings (NixOS's GRUB isn't signed).
{ ... }:
{
  virtualisation.hypervGuest.enable = true;
  devbox.disk = "/dev/sda";
  devbox.lanSsh = true;
}
