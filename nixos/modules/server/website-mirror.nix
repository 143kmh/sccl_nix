{ config, lib, pkgs, ... }:
let
  cfg = config.sccl.websiteMirror143;
  mirrorHost = "ru.143aim.club";
  edgeHost = "ru-edge.143aim.club";
  nginxSupportsResolve = lib.versionAtLeast (lib.getVersion config.services.nginx.package) "1.27.3";
  hasLoopbackResolver = config.services.unbound.enable
    && lib.elem "127.0.0.1" (config.services.unbound.settings.server.interface or [ ])
    && (config.services.unbound.settings.server.port or 53) == 53;
  ready = config.sccl.proxy.enable && config.services.nginx.enable
    && nginxSupportsResolve && hasLoopbackResolver && cfg.originTLSName == edgeHost;
in {
  options.sccl.websiteMirror143 = {
    enable = lib.mkEnableOption "143 Aim Club mirror (requires the dedicated HTTPS tunnel)";
    originTLSName = lib.mkOption {
      type = lib.types.nullOr (lib.types.enum [ edgeHost ]);
      default = null;
      description = "Explicitly selects the dedicated Cloudflare edge identity; no direct or primary-site fallback.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = ready;
      message = "The 143 mirror requires the existing general zone, Nginx >= 1.27.3, Unbound on 127.0.0.1:53 and explicit ru-edge.143aim.club.";
    }];

    services.nginx.commonHttpConfig = lib.mkIf ready ''
      log_format sccl_143_mirror_status
        '$time_iso8601 $status $upstream_status $request_time $upstream_response_time';
      # DNS updates are scoped to this upstream; do not change the host resolver.
      upstream sccl_143_edge_pool {
        zone sccl_143_edge_pool 64k;
        resolver 127.0.0.1 ipv6=off;
        resolver_timeout 5s;
        server ${edgeHost}:443 resolve;
      }
    '';

    services.nginx.virtualHosts.${mirrorHost} = lib.mkIf ready {
      enableACME = true;
      forceSSL = true;

      extraConfig = ''
        access_log /var/log/nginx/143-mirror-status.log sccl_143_mirror_status;
        # Normal upstream outcomes appear in the status log without request data.
        error_log /dev/null;
      '';

      locations."/" = {
        recommendedProxySettings = false;
        extraConfig = ''
          # No URI in proxy_pass: the dedicated gateway receives the original target.
          # The gateway is the only authority for routes, methods, redirects and sessions.
          proxy_pass https://sccl_143_edge_pool;
          proxy_http_version 1.1;
          proxy_connect_timeout 5s;
          proxy_send_timeout 10s;
          proxy_read_timeout 20s;
          proxy_next_upstream off;

          proxy_pass_request_headers off;
          proxy_set_header Host ${edgeHost};
          proxy_set_header Connection "";
          proxy_set_header Accept $http_accept;
          proxy_set_header Accept-Language $http_accept_language;
          proxy_set_header Content-Type $content_type;
          proxy_set_header Cookie $http_cookie;
          proxy_set_header Origin $http_origin;
          proxy_set_header Sec-Fetch-Site $http_sec_fetch_site;
          proxy_set_header Referer $http_referer;
          proxy_set_header User-Agent $http_user_agent;
          proxy_set_header If-None-Match $http_if_none_match;
          proxy_set_header If-Modified-Since $http_if_modified_since;
          proxy_set_header Range $http_range;
          proxy_set_header If-Range $http_if_range;

          proxy_ssl_server_name on;
          proxy_ssl_name ${edgeHost};
          proxy_ssl_verify on;
          proxy_ssl_verify_depth 4;
          proxy_ssl_trusted_certificate ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt;

          proxy_cache off;
          proxy_redirect off;
          proxy_ignore_headers X-Accel-Redirect;
          limit_req zone=general burst=20 nodelay;
          limit_req_status 429;
        '';
      };
    };
  };
}
