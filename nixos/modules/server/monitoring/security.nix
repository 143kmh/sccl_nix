{ config, lib, pkgs, ... }:
let
  cfg = config.sccl.monitoring;
  fw = config.networking.firewall;
  interfaces = [ config.networking.nat.externalInterface "wg0" ];
  names = {
    "22" = "ssh"; "25" = "smtp"; "53" = "dns"; "80" = "http"; "443" = "https";
    "465" = "smtps"; "587" = "submission"; "993" = "imaps"; "7881" = "livekit";
    "8081" = "sftpgo"; "8082" = "sftpgo"; "8448" = "matrix"; "25565" = "minecraft";
    "24454" = "voice"; "64738" = "mumble"; "50100-50200" = "livekit";
    ${toString config.sccl.wireguard.port} = "wireguard";
    other = "other";
  };
  ports = proto:
    let prefix = "allowed${lib.toUpper proto}Port";
    in map toString fw."${prefix}s"
      ++ map (r: "${toString r.from}-${toString r.to}") fw."${prefix}Ranges";
  chains = lib.cartesianProduct { device = interfaces; proto = [ "tcp" "udp" ]; };
  chainName = c: "${c.device}_${c.proto}";
  rules = pkgs.writeText "sccl-monitor.nft" ''
    destroy table inet sccl_monitor
    table inet sccl_monitor {
      ${lib.concatMapStringsSep "\n" (c: ''
        chain ${chainName c} {
          ${lib.concatMapStringsSep "\n" (port:
            lib.optionalString (port != "other") "${c.proto} dport ${port} "
            + ''counter return comment "${c.device} ${c.proto} ${port} ${names.${port} or "custom"}"''
          ) (ports c.proto ++ [ "other" ])}
        }
      '') chains}
      chain ingress {
        type filter hook prerouting priority -110; policy accept;
        ct direction reply return
        fib daddr type != local return
        ${lib.concatMapStringsSep "\n" (c: let
          match = if c.proto == "tcp" then "tcp flags & (syn | ack) == syn" else "meta l4proto udp";
        in ''iifname "${c.device}" ${match} goto ${chainName c}'') chains}
      }
    }
  '';
  dir = "/run/sccl-monitor";
  sandbox = {
    CapabilityBoundingSet = [ "CAP_NET_ADMIN" ];
    NoNewPrivileges = true;
    ProtectSystem = "strict";
    ProtectHome = true;
    PrivateTmp = true;
  };
in {
  options.sccl.monitoring.security.enable = lib.mkEnableOption "ingress, authentication and WireGuard monitoring";

  config = lib.mkIf cfg.security.enable {
    assertions = [{
      assertion = cfg.enable && config.services.nginx.enable && config.sccl.wireguard.enable
        && config.networking.nat.externalInterface != null;
      message = "Security monitoring requires monitoring, nginx, WireGuard and a NAT uplink";
    }];

    # nginx drops the default log. ffs
    services.nginx.commonHttpConfig = ''
      map $request_uri $sccl_probe {
        default 0;
        ~*^[^?]*/[.]env([./?]|$) env;
        ~*^[^?]*/[.]git(/|[?]|$) git;
        ~*^[^?]*/(wp-login[.]php|wp-admin|xmlrpc[.]php)(/|[?]|$) wordpress;
      }
      log_format sccl_probe 'sccl_probe=$sccl_probe';
      access_log /var/log/nginx/access.log combined;
      access_log syslog:server=unix:/dev/log,tag=sccl_probe,nohostname sccl_probe if=$sccl_probe;
    '';

    services.prometheus.exporters.node = {
      enabledCollectors = [ "textfile" ];
      extraFlags = [ "--collector.textfile.directory=${dir}" ];
    };

    # don't fuck with iptables
    systemd.services.sccl-ingress = {
      wantedBy = [ "multi-user.target" ];
      serviceConfig = sandbox // {
        Type = "oneshot";
        RemainAfterExit = true;
        RuntimeDirectory = "sccl-monitor";
        ExecStart = "${pkgs.nftables}/bin/nft -f ${rules}";
        ExecStop = "${pkgs.nftables}/bin/nft destroy table inet sccl_monitor";
      };
    };
    systemd.services.sccl-security-metrics = {
      requires = [ "sccl-ingress.service" ];
      after = [ "sccl-ingress.service" "wireguard-wg0.service" ];
      path = [ pkgs.nftables pkgs.wireguard-tools pkgs.jq ];
      serviceConfig = sandbox // {
        Type = "oneshot";
        ReadWritePaths = [ dir ];
      };
      script = ''
        set -euo pipefail
        wg show wg0 latest-handshakes > "$TMPDIR/peers"
        nft -j list table inet sccl_monitor |
          jq -er --argjson timestamp "$(date +%s)" --rawfile peers "$TMPDIR/peers" \
            -f ${./security.jq} > ${dir}/security.tmp
        mv ${dir}/security.tmp ${dir}/security.prom
      '';
      environment.TMPDIR = "/tmp";
    };
    systemd.timers.sccl-security-metrics = {
      wantedBy = [ "timers.target" ];
      timerConfig = { OnBootSec = "15s"; OnUnitActiveSec = "15s"; AccuracySec = "1s"; };
    };
  };
}
