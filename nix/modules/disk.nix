# One disk layout for every host. The BIOS boot partition plus the ESP let the
# same layout boot on legacy-BIOS VPSes and UEFI VMs (Hyper-V Gen2, TrueNAS).
{ config, lib, ... }:
{
  options.devbox.disk = lib.mkOption {
    type = lib.types.str;
    example = "/dev/vda";
    description = "Block device disko partitions and formats. Erased on install.";
  };

  config = {
    disko.devices.disk.main = {
      type = "disk";
      device = config.devbox.disk;
      content = {
        type = "gpt";
        partitions = {
          bios = {
            size = "1M";
            type = "EF02";
          };
          esp = {
            size = "512M";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          root = {
            size = "100%";
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/";
            };
          };
        };
      };
    };

    # disko fills in boot.loader.grub.devices from the EF02 partition.
    boot.loader.grub = {
      enable = lib.mkDefault true;
      efiSupport = true;
      efiInstallAsRemovable = true;
    };
  };
}
