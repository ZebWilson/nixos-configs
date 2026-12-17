# Conditional NVIDIA GPU support, toggled per host via `custom.nvidia.*`.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.custom.nvidia;
in
{
  options.custom.nvidia = {
    enable = lib.mkEnableOption "NVIDIA GPU driver and kernel configuration";

    prime = {
      enable = lib.mkEnableOption "NVIDIA PRIME render offload (hybrid Intel + NVIDIA)";

      intelBusId = lib.mkOption {
        type = lib.types.str;
        default = "PCI:0:2:0";
        description = "PCI bus ID of the integrated Intel GPU.";
      };

      nvidiaBusId = lib.mkOption {
        type = lib.types.str;
        default = "PCI:1:0:0";
        description = "PCI bus ID of the discrete NVIDIA GPU.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # Use default LTS kernel (newer bleeding-edge kernels can break proprietary Nvidia module builds)
    boot.kernelPackages = lib.mkDefault pkgs.linuxPackages;

    services.xserver.videoDrivers = [ "nvidia" ];

    hardware.graphics.enable = lib.mkDefault true;

    hardware.nvidia = {
      # Modesetting is required.
      modesetting.enable = true;

      # Nvidia power management. Saves VRAM across suspend/resume to avoid corruption.
      powerManagement.enable = true;

      # Fine-grained RTD3 power management turns off the dGPU when idle on hybrid setups.
      powerManagement.finegrained = lib.mkDefault cfg.prime.enable;

      prime = lib.mkIf cfg.prime.enable {
        offload.enable = true;
        intelBusId = cfg.prime.intelBusId;
        nvidiaBusId = cfg.prime.nvidiaBusId;
      };

      # Open kernel modules (recommended for Turing / RTX 20/30/40 series).
      open = true;

      nvidiaSettings = true;

      package = config.boot.kernelPackages.nvidiaPackages.stable;
    };
  };
}
