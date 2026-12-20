# 143 Aim Club: review-only HTTPS passthrough

Site only. This document does not enable a listener, add a WireGuard peer,
deploy a service, or change existing Nginx virtual hosts, firewall or DNS.
The relay does not terminate TLS and does not need the site's keys or tokens.

**One topology question:** What approved TCP ingress for `ru.143aim.club:443`
should forward to which dedicated public Hetzner HTTPS socket? Existing
Nginx already uses port 443. Do not attach a stream server to that socket,
assume a free address, or change its current bind. An existing ingress that
handles the outer TCP connection, or verified separate forwarding to an unused
local port, must be agreed before any host configuration is changed.

After agreement, Hetzner must present a trusted certificate for
`ru.143aim.club`, serve the intended website, and reject unintended hostnames
on that origin. Confirm that access restrictions at both ends permit the
specific path and that canonical redirects do not send visitors away from
the mirror. No DNS or certificate issuance is part of this review.

The existing NixOS Nginx package includes the `stream` and `ssl_preread`
modules. This is an example for an isolated **local** test, not a config
to enable as-is. The upstream address is a reserved documentation address.
A different bind is required for any ingress that cannot reach loopback.

```nix
services.nginx.streamConfig = ''
  map $ssl_preread_server_name $aim143_https_upstream {
    default "";
    ru.143aim.club 192.0.2.10:443;
  }

  server {
    listen 127.0.0.1:19444;
    ssl_preread on;
    proxy_connect_timeout 3s;
    proxy_pass $aim143_https_upstream;
  }
'';
```

For an explicitly approved local test, verify port availability, build and
check the generated Nginx config before activating, then compare the direct
origin and relay using the same hostname, expected status and redirect target.
For example, with the approved origin and local listener in place:

```sh
curl --disable --noproxy '*' --fail --silent --show-error --max-time 8 \
  --connect-to ru.143aim.club:443:127.0.0.1:19444 \
  -o /dev/null -w '%{http_code} %{redirect_url}\n' https://ru.143aim.club/
```

Require normal certificate verification; do not use `-k`. Check that an
unexpected TLS hostname is rejected. Use no login or production credentials.
No Origin CA keys or application data belong on the relay.
