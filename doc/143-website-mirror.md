# 143 Aim Club: dedicated HTTPS relay

This is the transport side only. It is **disabled on every host** until the
dedicated Hetzner gateway is built, tested and separately approved. The
mirror vhost `ru.143aim.club` uses its own ACME certificate and forceSSL.
It has one upstream: `ru-edge.143aim.club`, with TLS SNI and HTTP Host
fixed to that name and the edge certificate verified using public CAs.
The existing Unbound listener on `127.0.0.1:53` resolves that name only
for this Nginx upstream (Nginx 1.27.3+). DNS rotations do not need a
reload. IPv4 is used so the edge verifies the agreed IPv4 egress.
There is no hard-coded destination IP, direct fallback, primary-site
fallback or fallback to the temporary `ru-edge-check.143aim.club` probe.

## Contract before activation

- The dedicated gateway owns all path/method/redirect policy, static and
  media routes, and browser session enforcement. It must not be a general
  route into the primary app. Test blocks for admin, privilege changes,
  Sync, Discord Colors, bearer credentials and internal routes before
  publishing DNS. The relay has **no content URL allowlist**.
- The relay passes the original URI and query unchanged, including an
  approved HTTPS OAuth callback. It only forwards ordinary browser headers
  explicitly listed in the module, including cookies, Origin, Sec-Fetch-Site
  and Referer for application checks. Origin is not synthesized. It never forwards Authorization, client-supplied
  forwarding/identity headers, or a trusted gateway secret. The trusted
  gateway supplies its own mirror host/scheme identity internally.
- The relay does not strip response Set-Cookie or rewrite redirects. The
  application must issue only authorized mirror-specific host-only cookies
  and validate state, CSRF and exact HTTPS callback/return destinations.
  Expire any legacy site-wide sensitive cookies **before** mirror DNS goes
  live. The third-party TLS terminator can see and alter browser traffic,
  including session cookies, callback queries and response content.
- Publish only the dedicated upstream through a named Cloudflare Tunnel
  into the isolated Hetzner gateway. Keep the application off public origin
  ingress. The connector authenticates to Cloudflare with a dedicated
  credential stored only on Hetzner; it must also verify the gateway
  certificate and expected TLS name using the correct CA. Limit the tunnel
  to the exact hostname with a default deny/404.
- Add an exact-host Cloudflare WAF block for requests not from the approved
  relay egress IP, before any relevant skip rule. Match Cloudflare's actual
  peer IP, not a header supplied by a client. Bypass the Cloudflare cache on
  this upstream, including cookies and OAuth callbacks. Do not use the
  probe hostname to serve application traffic.
- Verify the edge certificate, the relay IP allowlist, tunnel routing and
  the gateway certificate before enabling the leaf. Verify separately that
  the public mirror can obtain its own ACME certificate. Do not relax any
  certificate verification to get around a provisioning failure.
- The HTTPS vhost logs only timestamp, status and timings; no IP, path,
  query or headers. Raw HTTPS transport error messages are discarded
  because they can include the full request. NixOS generates its own
  forceSSL port-80 redirect server, which inherits existing host log
  settings. Only HTTPS provider callbacks are permitted; no OAuth codes
  or credentials may be sent via plain HTTP. The gateway must likewise
  keep sensitive request data out of its logs.

## Limits and test plan

The existing `general` per-address bucket is reused (burst 20, HTTP 429);
other vhosts with `general` share that budget. With DNS-only clients this
uses the actual ingress address, not an untrusted forwarded header.
Upstream connect/send/read timeouts are 5/10/20 seconds; these are
operation/inactivity limits, not an overall request deadline.
No relay cache is enabled. Media bandwidth scales with viewer traffic.
Check Cloudflare's service terms and approved video delivery before serving
guide MP4s via the tunnel.

Before enabling, prove the gateway serves newly published URLs without
relay configuration changes; verify private route rejects, credential-free
errors, dedicated certificate failures, valid HTTPS OAuth redirects and
cookie audience using only approved test accounts. Check browser behavior
with the explicit header list; no internal Next router or bearer headers
are passed by default. Keep the current public configuration unchanged
until both halves are accepted. Roll back by disabling the option and
reverting any separately approved DNS change.
