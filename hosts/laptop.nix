# Host-specific hardware configuration for the Lenovo LOQ 15IAX9 laptop.
{ ... }:

{
  imports = [
    ../hardware-configuration.nix
  ];

  networking.hostName = "laptop";
  networking.networkmanager.wifi.powersave = false;

  # For saving QLC disks from too much write during builds - use RAM for /tmp
  boot.tmp.useTmpfs = true;
  boot.tmp.tmpfsSize = "50%";

  # Fix: DDR5 SPD temperature sensor (spd5118) fails to resume from S3 sleep
  # with error -6 (ENXIO), causing post-resume hangs. Disable its suspend hook.
  boot.extraModprobeConfig = "options spd5118 disable_suspend=1";

  custom.nvidia = {
    enable = true;
    prime = {
      enable = true;
      intelBusId = "PCI:0:2:0";
      nvidiaBusId = "PCI:1:0:0";
    };
  };
}
