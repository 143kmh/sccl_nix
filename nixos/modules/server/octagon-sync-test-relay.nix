{ config, lib, pkgs, ... }:
let
  cfg = config.sccl.proxy.octagonSyncTestRelay;
  ipv4Octet = "(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9][0-9]|[0-9])";
  privateIPv4 = "(10([.]${ipv4Octet}){3}|172[.](1[6-9]|2[0-9]|3[01])([.]${ipv4Octet}){2}|192[.]168([.]${ipv4Octet}){2})";
  hasDedicatedPeer = cfg.upstreamIPv4 != null
    && builtins.length (builtins.filter
      (peer: builtins.elem "${cfg.upstreamIPv4}/32" peer.allowedIPs)
      config.sccl.wireguard.peers) == 1;
  ready = config.sccl.proxy.enable && config.sccl.wireguard.enable && hasDedicatedPeer;
in {
  options.sccl.proxy.octagonSyncTestRelay = {
    enable = lib.mkEnableOption "loopback-only Octagon Sync TLS test relay";
    upstreamIPv4 = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching privateIPv4);
      default = null;
      description = "RFC1918 address of the dedicated Hetzner HTTPS listener reached via wg0.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = ready;
      message = "The Octagon Sync test relay requires sccl.proxy.enable, sccl.wireguard.enable (wg0), and exactly one sccl.wireguard peer advertising upstreamIPv4/32.";
    }];

    # One unprivileged process per connection; no changes to Nginx or host firewall.
    systemd.sockets.octagon-sync-test-relay = lib.mkIf ready {
      description = "Octagon Sync test relay (loopback only)";
      wantedBy = [ "sockets.target" ];
      socketConfig = {
        ListenStream = "127.0.0.1:19443";
        Accept = true;
        MaxConnections = 8;
      };
    };

    systemd.services."octagon-sync-test-relay@" = lib.mkIf ready {
      description = "Octagon Sync test relay connection";
      after = [ "wireguard-wg0.service" ];
      unitConfig.Requisite = "wireguard-wg0.service";
      serviceConfig = {
        ExecStart = "${pkgs.python3}/bin/python3 -I ${./octagon-sync-test-relay.py} ${cfg.upstreamIPv4}";
        StandardInput = "socket";
        StandardOutput = "journal";
        DynamicUser = true;
        NoNewPrivileges = true;
        CapabilityBoundingSet = "";
        RestrictAddressFamilies = [ "AF_INET" ];
        RuntimeMaxSec = "30s";
      };
    };
  };
}
