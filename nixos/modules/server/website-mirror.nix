{ config, lib, pkgs, ... }:
let
  cfg = config.sccl.websiteMirror143;
  mirrorHost = "ru.143aim.club";
  originHost = "ru-origin.143aim.club";
  octet = "(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9][0-9]|[0-9])";
  ready = config.sccl.proxy.enable && config.services.nginx.enable
    && cfg.originIPv4 != null && cfg.originTLSName == originHost;
in {
  options.sccl.websiteMirror143 = {
    enable = lib.mkEnableOption "143 Aim Club mirror (requires the dedicated Hetzner gateway)";
    originIPv4 = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "${octet}([.]${octet}){3}");
      default = null;
      description = "Direct IPv4 of the verified dedicated Hetzner HTTPS gateway.";
    };
    originTLSName = lib.mkOption {
      type = lib.types.nullOr (lib.types.enum [ originHost ]);
      default = null;
      description = "Explicitly selects the dedicated HTTPS gateway identity; no primary-site fallback.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = ready;
      message = "The 143 mirror requires existing Nginx, the general zone and explicit direct IPv4 plus ru-origin.143aim.club.";
    }];

    services.nginx.appendHttpConfig = lib.mkIf ready ''
      log_format sccl_143_mirror_status
        '$time_iso8601 $status $upstream_status $request_time $upstream_response_time';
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
          proxy_pass https://${cfg.originIPv4};
          proxy_http_version 1.1;
          proxy_connect_timeout 5s;
          proxy_send_timeout 10s;
          proxy_read_timeout 20s;
          proxy_next_upstream off;

          proxy_pass_request_headers off;
          proxy_set_header Host ${originHost};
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
          proxy_ssl_name ${originHost};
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
