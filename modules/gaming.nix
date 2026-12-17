# Optional gaming module (Lutris + Proton-GE + GameMode, no Steam required).
# Import only on hosts that need gaming support.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  # 32-bit Vulkan/OpenGL and PipeWire ALSA support for Wine/Proton prefixes
  hardware.graphics.enable32Bit = true;
  services.pipewire.alsa.support32Bit = true;

  # Expose `nvidia-offload` on hybrid NVIDIA PRIME offload hosts
  hardware.nvidia.prime.offload.enableOffloadCmd =
    lib.mkIf config.hardware.nvidia.prime.offload.enable true;

  # Native kernel NT synchronization primitive for Wine/Proton
  boot.kernelModules = [ "ntsync" ];

  programs.gamemode.enable = true;

  users.users.zeb = {
    extraGroups = [ "gamemode" ];

    packages = with pkgs; [
      (lutris.override {
        extraPkgs =
          pkgs: with pkgs; [
            wineWow64Packages.staging
            winetricks
            mangohud
            umu-launcher
            gamemode
          ];
      })
      wineWow64Packages.staging
      winetricks
      mangohud
      umu-launcher
    ];
  };

  systemd.user.tmpfiles.rules = [
    "d %h/.local/share/Steam/compatibilitytools.d 0755 - - -"
    "L+ %h/.local/share/Steam/compatibilitytools.d/GE-Proton - - - - ${pkgs.proton-ge-bin.steamcompattool}"
  ];

  environment.sessionVariables = {
    STEAM_EXTRA_COMPAT_TOOLS_PATHS = "${pkgs.proton-ge-bin.steamcompattool}";
  };
}
