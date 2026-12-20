{ config, lib, pkgs, ... }:
let
  cfg = config.sccl.websiteMirror143;
  mirrorHost = "ru.143aim.club";
  octet = "(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9][0-9]|[0-9])";
  ready = config.sccl.proxy.enable && config.services.nginx.enable && cfg.originIPv4 != null
    && cfg.originTLSName != null && cfg.originTLSName != mirrorHost;

  relayWith = { query ? "", before ? "" }: {
    recommendedProxySettings = false;
    extraConfig = before + ''
      # Use the allowed, normalized path, never the original URI or raw query.
      proxy_pass https://${cfg.originIPv4}$uri${query};
      proxy_http_version 1.1;
      proxy_connect_timeout 5s;
      proxy_send_timeout 10s;
      proxy_read_timeout 20s;
      proxy_pass_request_headers off;
      proxy_pass_request_body off;
      proxy_set_header Host ${cfg.originTLSName};
      proxy_set_header Connection "";
      proxy_set_header Content-Length "";
      proxy_set_header Cookie "";
      proxy_set_header Authorization "";

      proxy_ssl_server_name on;
      proxy_ssl_name ${cfg.originTLSName};
      proxy_ssl_verify on;
      proxy_ssl_verify_depth 4;
      proxy_ssl_trusted_certificate ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt;

      proxy_ignore_headers X-Accel-Redirect;
      proxy_hide_header Set-Cookie;
      proxy_hide_header WWW-Authenticate;
      proxy_hide_header Refresh;
      proxy_hide_header Location;
      proxy_redirect off;
      proxy_intercept_errors on;
      error_page 301 302 303 307 308 = @website_mirror_143_blocked;
    '';
  };
  pages = location: location // {
    extraConfig = location.extraConfig + ''
      limit_req zone=general burst=20 nodelay;
      limit_req_status 429;
    '';
  };
  relay = relayWith { };
  guideVideo = relay // {
    extraConfig = relay.extraConfig + ''
      # The guide downloads a complete clip and seeks within a local Blob.
      max_ranges 0;
      proxy_hide_header Accept-Ranges;
    '';
  };
  octagon = relayWith {
    query = "$website_mirror_143_query";
    before = ''
      set $website_mirror_143_query "";
      set $website_mirror_143_league "";
      if ($arg_tab ~ "^(card|fighters|championship|history)$") {
        set $website_mirror_143_query "$website_mirror_143_query&tab=$1";
      }
      if ($arg_design = "arena5") {
        set $website_mirror_143_query "$website_mirror_143_query&design=arena5";
      }
      if ($arg_view = "league") {
        set $website_mirror_143_league "league";
      }
      if ($arg_mode = "quick") {
        set $website_mirror_143_query "$website_mirror_143_query&mode=quick";
        set $website_mirror_143_league "league";
      }
      if ($arg_week ~ "^[1-9][0-9]{0,2}$") {
        set $website_mirror_143_query "$website_mirror_143_query&week=$arg_week";
      }
      if ($website_mirror_143_league = "league") {
        set $website_mirror_143_query "$website_mirror_143_query&view=league";
      }
      if ($website_mirror_143_query ~ "^&(.*)$") {
        set $website_mirror_143_query "?$1";
      }
    '';
  };
  localRedirect = path: {
    return = "302 ${path}";
    extraConfig = "absolute_redirect off;";
  };
in {
  options.sccl.websiteMirror143 = {
    enable = lib.mkEnableOption "public read-only 143 Aim Club website mirror";
    originIPv4 = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "${octet}([.]${octet}){3}");
      default = null;
      description = "Verified direct Hetzner IPv4 for the public HTTPS origin.";
    };
    originTLSName = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "([a-z0-9]([a-z0-9-]*[a-z0-9])?[.])*143aim[.]club");
      default = null;
      description = "Verified origin SNI and HTTP Host, distinct from the mirror hostname.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = ready;
      message = "The read-only 143 mirror requires sccl.proxy (the general rate zone), existing Nginx and explicit direct origin IPv4 and TLS name (not ru.143aim.club).";
    }];

    services.nginx.virtualHosts.${mirrorHost} = lib.mkIf ready {
      enableACME = true;
      forceSSL = true;

      extraConfig = ''
        if ($request_method !~ "^(GET|HEAD)$") { return 405; }
        # Return the public landing before either proxied location can intercept redirects.
        absolute_redirect off;
        set $website_mirror_143_mine "$uri:$arg_tab";
        if ($website_mirror_143_mine ~ "^(/(?:en/)?tournaments/octagon):(?i:mine)$") { return 302 $1; }
        add_header X-Robots-Tag "noindex, nofollow" always;
      '';

      locations = {
        "= /" = pages relay;
        "= /en" = pages relay;
        "= /reaction" = localRedirect "/reaction/simple";
        "= /en/reaction" = localRedirect "/en/reaction/simple";
        "~ ^/(?:en/)?(?:converter|reaction/(?:simple|choice)|resources(?:/static-clicking)?|tournaments/octagon/rules)$" = pages relay;
        "~ ^/(?:en/)?tournaments/octagon$" = pages octagon;
        "~ ^/(?:_next/static|decadence-assets)/[A-Za-z0-9_./-]+$" = relay;
        "~ ^/media/guides/static-clicking/(?:cluster-tempo|bardoz-zeonlo-slow|donk-anticipation-clean)[.]webp$" = relay;
        "~ ^/media/guides/static-clicking/(?:cluster-tempo|bardoz-zeonlo-slow|donk-anticipation-clean)[.]mp4$" = guideVideo;
        "= /favicon.ico" = relay;
        "@website_mirror_143_blocked".return = "404";
        "/".return = "404";
      };
    };
  };
}
