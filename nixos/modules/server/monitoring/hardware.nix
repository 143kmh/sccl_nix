{ config, lib, pkgs, ... }:
let
  cfg = config.sccl.monitoring;
  dir = "/run/sccl-monitor";
  disk = config.disko.devices.disk.main.device;
  service = {
    Type = "oneshot";
    ProtectSystem = "strict";
    ProtectHome = true;
    NoNewPrivileges = true;
    ReadWritePaths = [ dir ];
  };
  timer = interval: {
    wantedBy = [ "timers.target" ];
    timerConfig = { OnBootSec = "15s"; OnUnitActiveSec = interval; AccuracySec = "1s"; };
  };
in {
  options.sccl.monitoring.hardware.enable = lib.mkEnableOption "cpu energy and ssd wear";

  config = lib.mkIf (cfg.enable && cfg.hardware.enable) {
    systemd.timers.sccl-power = timer "15s";
    systemd.services.sccl-power = {
      serviceConfig = service // {
        PrivateDevices = true;
        ExecStart = "${pkgs.bash}/bin/bash ${./power.sh} /sys/class/powercap/intel-rapl:0 ${dir}";
      };
      path = [ pkgs.coreutils ];
    };

    systemd.timers.sccl-smart = timer "5min";
    systemd.services.sccl-smart = {
      serviceConfig = service // {
        DevicePolicy = "closed";
        DeviceAllow = [ "${disk} rw" ];
      };
      path = [ pkgs.smartmontools pkgs.jq ];
      script = ''
        set -euo pipefail
        status=0
        smartctl -j -q noserial -i -A -H -l devstat ${lib.escapeShellArg disk} > ${dir}/smart.tmp || status=$?
        # don't drop a failing disk's stats
        if (( status & 7 )); then exit "$status"; fi
        jq -er -f ${./smart.jq} ${dir}/smart.tmp > ${dir}/smart.prom.tmp
        mv ${dir}/smart.prom.tmp ${dir}/smart.prom
        rm ${dir}/smart.tmp
      '';
    };
  };
}
