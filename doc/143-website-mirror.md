# 143 Aim Club: dedicated HTTPS relay

This is the transport side only. It is **disabled on every host** until the
dedicated Hetzner gateway is built, tested and separately approved. The
mirror vhost `ru.143aim.club` uses its own ACME certificate and forceSSL.
It has one upstream: an explicitly verified direct Hetzner IPv4 with TLS SNI
and HTTP Host both set to `ru-origin.143aim.club`. It never falls back to
`143aim.club`, `www`, or an unverified certificate.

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
- Verify the direct origin certificate and expected hostname instead of
  using the main-site or CDN IP/name as a fallback. Confirm public DNS and
  HTTP-01/port 80/CAA separately before requesting issuance. Do not relax
  certificate validation to get around a provisioning failure.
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
No relay cache is enabled. With full media downloads, origin and relay
bandwidth still scale with uncached viewer traffic.

Before enabling, prove the gateway serves newly published URLs without
relay configuration changes; verify private route rejects, credential-free
errors, dedicated certificate failures, valid HTTPS OAuth redirects and
cookie audience using only approved test accounts. Check browser behavior
with the explicit header list; no internal Next router or bearer headers
are passed by default. Keep the current public configuration unchanged
until both halves are accepted. Roll back by disabling the option and
reverting any separately approved DNS change.
