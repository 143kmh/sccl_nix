{ config, lib, pkgs, ... }:
let
  cfg = config.sccl.proxy;
  serverCfg = config.sccl.server;
  syncRelay = cfg.octagonSyncTestRelay;
  ipv4Octet = "(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9][0-9]|[0-9])";
in {
  options.sccl.proxy = {
    enable = lib.mkEnableOption "nginx reverse proxy with ACME wildcard";
    octagonSyncTestRelay = {
      enable = lib.mkEnableOption "loopback-only Octagon Sync TLS test relay";
      upstreamIPv4 = lib.mkOption {
        type = lib.types.nullOr (lib.types.strMatching "${ipv4Octet}([.]${ipv4Octet}){3}");
        default = null;
        description = "Private IPv4 of the dedicated Octagon Sync HTTPS listener on Hetzner, reached over WireGuard.";
      };
    };
    sites = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          upstream = lib.mkOption {
            type = lib.types.str;
            description = "Upstream address (e.g. http://127.0.0.1:8080 or http://10.69.0.2:80)";
          };
          extraConfig = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = "Extra nginx location config";
          };
          extraServerConfig = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = "Extra nginx server-level config (e.g. static location blocks)";
          };
          rateLimit = lib.mkOption {
            type = lib.types.str;
            default = "zone=general burst=20 nodelay";
            description = "arguments for nginx limit_req on the proxy location";
          };
        };
      });
      default = {};
      description = "Virtual host sites to proxy";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !syncRelay.enable || syncRelay.upstreamIPv4 != null;
        message = "sccl.proxy.octagonSyncTestRelay requires the private Hetzner HTTPS listener IPv4.";
      }
    ];

    # nginx must read ACME certs (dir is rwxr-x--- acme:acme)
    users.users.nginx.extraGroups = [ "acme" ];

    services.nginx = {
      enable = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;
      recommendedOptimisation = true;
      recommendedGzipSettings = true;
      recommendedBrotliSettings = true;

      # Separate loopback socket: existing HTTPS virtual hosts keep port 443.
      # This is raw TCP: no local TLS termination or PROXY-header injection.
      streamConfig = lib.mkIf (syncRelay.enable && syncRelay.upstreamIPv4 != null) ''
        server {
          listen 127.0.0.1:19443;
          proxy_connect_timeout 3s;
          proxy_timeout 30s;
          proxy_pass ${syncRelay.upstreamIPv4}:443;
        }
      '';

      appendHttpConfig = ''
        limit_req_zone $binary_remote_addr zone=general:10m rate=10r/s;
        limit_req_zone $binary_remote_addr zone=api:10m rate=30r/s;
        limit_req_zone $binary_remote_addr zone=interactive:10m rate=100r/s;
        server_names_hash_bucket_size 128;
      '';
    };

    # ACME wildcard certificate
    security.acme = {
      acceptTerms = true;
      defaults.email = serverCfg.acmeEmail;
      certs."wildcard.${serverCfg.domain}" = {
        domain = "*.${serverCfg.domain}";
        dnsProvider = "cloudflare";
        environmentFile = "/etc/nixos/secrets/cloudflare-acme.env";
        extraDomainNames = [ serverCfg.domain ];
      };
    };

    sops.secrets."cloudflare/api-token" = {
      sopsFile = ../../../secrets/infra.yaml;
      path = "/etc/nixos/secrets/cloudflare-api-token.env";
      owner = "acme";
      group = "acme";
      mode = "0400";
    };

    # cf-dns-sync reads the raw token above
    sops.templates."cloudflare-acme" = {
      content = ''
        CLOUDFLARE_DNS_API_TOKEN=${config.sops.placeholder."cloudflare/api-token"}
        LEGO_DNS_RESOLVERS=1.1.1.1:53,8.8.8.8:53,1.0.0.1:53
      '';
      path = "/etc/nixos/secrets/cloudflare-acme.env";
      owner = "acme";
      group = "acme";
      mode = "0400";
    };

    # all virtual hosts: default catch-all + site proxies
    services.nginx.virtualHosts = lib.mkMerge [
      {
        "_${serverCfg.domain}" = {
          default = true;
          forceSSL = true;
          sslCertificate = "/var/lib/acme/wildcard.${serverCfg.domain}/fullchain.pem";
          sslCertificateKey = "/var/lib/acme/wildcard.${serverCfg.domain}/key.pem";
          locations."/" = {
            return = "404";
          };
        };
      }
      (lib.mapAttrs' (name: site:
        lib.nameValuePair "${name}.${serverCfg.domain}" ({
          forceSSL = true;
          sslCertificate = "/var/lib/acme/wildcard.${serverCfg.domain}/fullchain.pem";
          sslCertificateKey = "/var/lib/acme/wildcard.${serverCfg.domain}/key.pem";
          locations."/" = {
            proxyPass = site.upstream;
            extraConfig = site.extraConfig + ''
              limit_req ${site.rateLimit};
            '';
          };
        } // lib.optionalAttrs (site.extraServerConfig != "") {
          extraConfig = site.extraServerConfig;
        })
      ) cfg.sites)
    ];
  };
}
