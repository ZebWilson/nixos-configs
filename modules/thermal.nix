# Thermal and power tuning for Lenovo LOQ 15IAX9 (i5-12450HX + RTX 4060).
# Replicates the validated Windows ThrottleStop / Set-LenovoMode / GPU tuning
# without overriding Lenovo EC power limits or breaking NVIDIA RTD3 D3cold.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  intelUndervolt = pkgs."intel-undervolt";

  # ThrottleStop stores 1/1024 V steps (0xEF200000 = 135 steps = -131.84 mV;
  # 0xEE800000 = 140 steps = -136.72 mV WHEA threshold).
  # intel-undervolt takes true mV and multiplies by 1.024:
  # -133.79 mV -> 137 FIVR steps (0xEEE00000, 3 steps shy of -140).
  # PROCHOT_Offset0 = 0xA -> -10 C thermal limit (90 C).
  # NoSetPL = 0xF -> leave PL1/PL2 to the Lenovo EC.
  undervoltConf = ''
    enable no

    undervolt 0 'CPU' -133.79
    undervolt 2 'CPU Cache' -133.79
    undervolt 5 'E-Core L2' -133.79

    tjoffset -10

    interval 5000
    daemon undervolt:once
    daemon tjoffset
  '';

  # Matches Set-LenovoMode.ps1: Performance on AC, Balanced on battery.
  lenovoAutoProfile = pkgs.writeShellScript "lenovo-auto-power-profile" ''
    set -euo pipefail
    ac_online="$(cat /sys/class/power_supply/ACAD/online 2>/dev/null || echo 0)"
    if [ "$ac_online" = "1" ]; then
      target="performance"
    else
      target="balanced"
    fi
    exec ${pkgs.power-profiles-daemon}/bin/powerprofilesctl set "$target"
  '';

  # Validated RTX 4060 Laptop GPU tuning (+235 core, +700 mem, 2550 MHz cap;
  # +260/+600 hit Xid 109 CTX SWITCH TIMEOUT; >+700 mem plateaued).
  # Runs on-demand rather than polling so finegrained D3cold power management
  # can still turn off the RTX 4060 when idle.
  gpuTune = pkgs.writers.writePython3Bin "gpu-tune" { } ''
    import ctypes
    import os
    import subprocess
    import sys

    NVML_PATHS = [
        "/run/opengl-driver/lib/libnvidia-ml.so.1",
        "/run/opengl-driver/lib/libnvidia-ml.so",
    ]
    NVIDIA_SMI = (
        "${config.hardware.nvidia.package.bin}"
        "/bin/nvidia-smi"
    )
    CORE_OFFSET_MHZ = 235
    MEM_OFFSET_MHZ = 700
    MAX_GPU_CLOCK_MHZ = 2550
    MIN_GPU_CLOCK_MHZ = 210

    BOUNDS = {
        "core_mhz": (-300, 300),
        "mem_mhz": (-500, 1000),
        "max_clock_mhz": (1200, 3105),
    }


    def parse_bounded(name, raw):
        val = int(raw)
        lo, hi = BOUNDS[name]
        if not lo <= val <= hi:
            raise ValueError(f"{name}={val} out of safe bounds [{lo}, {hi}]")
        return val


    def load_nvml():
        for path in NVML_PATHS:
            if os.path.exists(path):
                lib = ctypes.CDLL(path)
                rc = lib.nvmlInit_v2()
                if rc != 0:
                    raise RuntimeError(f"nvmlInit_v2 failed with code {rc}")
                return lib
        raise FileNotFoundError(
            "libnvidia-ml.so not found in /run/opengl-driver/lib"
        )


    def get_handle(lib):
        handle = ctypes.c_void_p()
        rc = lib.nvmlDeviceGetHandleByIndex_v2(0, ctypes.byref(handle))
        if rc != 0:
            raise RuntimeError(f"nvmlDeviceGetHandleByIndex_v2 failed: {rc}")
        return handle


    def require_root():
        if os.geteuid() != 0:
            raise PermissionError("Root privileges required (run with sudo).")


    def cmd_apply(
        core_mhz=CORE_OFFSET_MHZ,
        mem_mhz=MEM_OFFSET_MHZ,
        max_clk_mhz=MAX_GPU_CLOCK_MHZ,
    ):
        require_root()
        lib = load_nvml()
        try:
            h = get_handle(lib)
            for fn_name, val in [
                ("nvmlDeviceSetGpcClkVfOffset", core_mhz),
                ("nvmlDeviceSetMemClkVfOffset", mem_mhz),
            ]:
                fn = getattr(lib, fn_name)
                fn.argtypes = [ctypes.c_void_p, ctypes.c_int]
                rc = fn(h, val)
                if rc != 0:
                    raise RuntimeError(f"{fn_name}({val}) failed with code {rc}")
        finally:
            lib.nvmlShutdown()

        subprocess.run(
            [NVIDIA_SMI, "-lgc", f"{MIN_GPU_CLOCK_MHZ},{max_clk_mhz}"],
            check=True,
        )
        cmd_status()


    def cmd_reset():
        require_root()
        lib = load_nvml()
        try:
            h = get_handle(lib)
            offsets = (
                "nvmlDeviceSetGpcClkVfOffset",
                "nvmlDeviceSetMemClkVfOffset",
            )
            for fn_name in offsets:
                fn = getattr(lib, fn_name)
                fn.argtypes = [ctypes.c_void_p, ctypes.c_int]
                rc = fn(h, 0)
                if rc != 0:
                    raise RuntimeError(f"{fn_name}(0) failed with code {rc}")
        finally:
            lib.nvmlShutdown()

        subprocess.run([NVIDIA_SMI, "-rgc"], check=True)
        cmd_status()


    def cmd_status():
        lib = load_nvml()
        try:
            h = get_handle(lib)
            gpc_off = ctypes.c_int()
            mem_off = ctypes.c_int()
            lib.nvmlDeviceGetGpcClkVfOffset.argtypes = [
                ctypes.c_void_p,
                ctypes.POINTER(ctypes.c_int),
            ]
            lib.nvmlDeviceGetMemClkVfOffset.argtypes = [
                ctypes.c_void_p,
                ctypes.POINTER(ctypes.c_int),
            ]
            rc_gpc = lib.nvmlDeviceGetGpcClkVfOffset(h, ctypes.byref(gpc_off))
            rc_mem = lib.nvmlDeviceGetMemClkVfOffset(h, ctypes.byref(mem_off))
            gpc_str = f"{gpc_off.value:+d} MHz" if rc_gpc == 0 else f"err {rc_gpc}"
            mem_str = f"{mem_off.value:+d} MHz" if rc_mem == 0 else f"err {rc_mem}"
            print(f"GPU VF offsets : core {gpc_str}, mem {mem_str}")
        finally:
            lib.nvmlShutdown()

        query = (
            "--query-gpu=temperature.gpu,power.draw,"
            "power.limit,clocks.gr,clocks.mem"
        )
        subprocess.run(
            [NVIDIA_SMI, query, "--format=csv"],
            check=False,
        )


    def main():
        action = sys.argv[1] if len(sys.argv) > 1 else "status"
        if action == "apply":
            if len(sys.argv) > 5:
                print(
                    "Usage: gpu-tune apply [core_mhz [mem_mhz [max_clock_mhz]]]",
                    file=sys.stderr,
                )
                sys.exit(2)
            core_mhz = (
                parse_bounded("core_mhz", sys.argv[2])
                if len(sys.argv) > 2
                else CORE_OFFSET_MHZ
            )
            mem_mhz = (
                parse_bounded("mem_mhz", sys.argv[3])
                if len(sys.argv) > 3
                else MEM_OFFSET_MHZ
            )
            max_clk = (
                parse_bounded("max_clock_mhz", sys.argv[4])
                if len(sys.argv) > 4
                else MAX_GPU_CLOCK_MHZ
            )
            cmd_apply(core_mhz, mem_mhz, max_clk)
        elif action == "reset":
            cmd_reset()
        elif action == "status":
            cmd_status()
        else:
            print(
                "Usage: gpu-tune [status|apply [core mem max_clk]|reset]",
                file=sys.stderr,
            )
            sys.exit(2)


    if __name__ == "__main__":
        main()
  '';

  thermalStatus = pkgs.writeShellScriptBin "thermal-status" ''
    echo "=== Platform Profile ==="
    echo "powerprofilesctl: $(${pkgs.power-profiles-daemon}/bin/powerprofilesctl get 2>/dev/null || echo unknown)"
    echo "platform_profile: $(cat /sys/firmware/acpi/platform_profile 2>/dev/null || echo unknown)"
    echo "AC online       : $(cat /sys/class/power_supply/ACAD/online 2>/dev/null || echo unknown)"

    echo
    echo "=== CPU Temps (coretemp) ==="
    for d in /sys/class/hwmon/hwmon*; do
      if [ "$(cat "$d/name" 2>/dev/null)" = "coretemp" ]; then
        for lbl in "$d"/temp*_label; do
          inp="''${lbl%_label}_input"
          val="$(cat "$inp" 2>/dev/null || echo 0)"
          printf "  %-14s %d.%d C\n" "$(cat "$lbl"):" "$((val / 1000))" "$(((val % 1000) / 100))"
        done
      fi
    done

    echo
    echo "=== CPU Undervolt ==="
    if [ "$(id -u)" = "0" ]; then
      ${intelUndervolt}/bin/intel-undervolt read
    else
      echo "  (run with sudo to read MSR 0x150 offsets)"
    fi

    echo
    echo "=== GPU ==="
    ${gpuTune}/bin/gpu-tune status 2>/dev/null || echo "  GPU unavailable"
  '';
in
{
  # Required for intel-undervolt (/dev/cpu/*/msr)
  boot.kernelModules = [ "msr" ];

  environment.etc."intel-undervolt.conf".text = undervoltConf;

  environment.systemPackages = [
    intelUndervolt
    gpuTune
    thermalStatus
  ];

  systemd.services.intel-undervolt = {
    description = "Apply Intel CPU FIVR undervolt and PROCHOT offset";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-modules-load.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${intelUndervolt}/bin/intel-undervolt apply";
    };
  };

  systemd.services.gpu-tune = {
    description = "Apply NVIDIA RTX 4060 VF offset and clock cap";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-modules-load.service" "systemd-udevd.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${gpuTune}/bin/gpu-tune apply";
    };
  };

  # Allow passwordless `gpu-tune` for boot/resume/GameMode hooks.
  # Because NVIDIA RTD3 finegrained D3cold resets GPU VF offsets whenever the
  # dGPU powers down and wakes back up, re-apply on GameMode start as well.
  security.sudo.extraRules = [
    {
      users = [ "zeb" ];
      commands = [
        {
          command = "${gpuTune}/bin/gpu-tune";
          options = [ "NOPASSWD" ];
        }
        {
          command = "/run/current-system/sw/bin/gpu-tune";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  programs.gamemode.settings.custom = lib.mkIf config.programs.gamemode.enable {
    start = "/run/wrappers/bin/sudo -n ${gpuTune}/bin/gpu-tune apply";
    end = "/run/wrappers/bin/sudo -n ${gpuTune}/bin/gpu-tune reset";
  };

  systemd.services.lenovo-power-profile = {
    description = "Switch Lenovo platform profile based on AC power state";
    wantedBy = [ "multi-user.target" ];
    after = [ "power-profiles-daemon.service" ];
    requires = [ "power-profiles-daemon.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = lenovoAutoProfile;
    };
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="power_supply", ENV{POWER_SUPPLY_NAME}=="ACAD", ACTION=="change", TAG+="systemd", ENV{SYSTEMD_WANTS}="lenovo-power-profile.service"
  '';

  # FIVR MSRs, GPU VF offsets, and EC thermal mode are reset across S3 sleep/resume.
  powerManagement.resumeCommands = ''
    ${intelUndervolt}/bin/intel-undervolt apply || true
    ${gpuTune}/bin/gpu-tune apply || true
    ${lenovoAutoProfile} || true
  '';
}
