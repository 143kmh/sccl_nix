# 143 Aim Club: read-only website mirror

Optional host `ru.143aim.club` on the existing Nginx, disabled by default.
It uses its own ACME certificate and redirects HTTP to HTTPS. The relay
terminates browser TLS; a separate connection to the direct Hetzner origin
requires a trusted certificate with the configured name.

## Before enabling

1. Confirm that the direct Hetzner IPv4 and TLS/HTTP name work together, with
   ordinary CA verification. From an approved client use
   `curl --resolve NAME:443:IP https://NAME/` and inspect the normal response.
   Do not use `-k`, a guessed SNI, or a Cloudflare edge address instead of the
   direct origin. An Origin CA certificate is not normally public-CA trusted.
   Require the direct canonical app hostname with a nonredirecting response;
   a name such as `www.143aim.club` that redirects to the canonical site is not
   a suitable upstream.
2. Check the site's actual login responses, cookie writes and logout before
   publishing any DNS. **Cookies with `Domain=143aim.club` are not safe
   here.** Session/Steam/Discord/auth cookies on the main site must be
   host-only, with no parent-domain cookies left valid; expire any legacy
   domain cookies and assess existing browser sessions before cutover. The
   relay operator can see incoming cookies before filters and can see or alter
   all mirrored content. Do not enable if that trust boundary is unacceptable.
3. Confirm the mirror DNS name, destination, and ACME challenge plan with the
   operator. By default the dedicated Nginx vhost uses HTTP-01. Ensure public
   port 80 and the exact challenge path reach this Nginx, IPv4/IPv6 records are
   correct, and existing CAA allows the issuer. Do not reuse the operator's
   unrelated wildcard certificate. Authorize DNS and issuance before enabling.
4. In the approved host configuration only, set
   `sccl.websiteMirror143.{enable,originIPv4,originTLSName}`.
   Build the selected host before activation. An unsuccessful ACME or origin
   certificate check is a blocker, not a reason to disable verification.

## Scope and checks

Only GET/HEAD to the canonical Russian and English public routes explicitly
listed in the module are forwarded; the allowlist also includes Next static
bundles, the art/font directory, the three public static-clicking guide posters and MP4s,
and the favicon. The other guides and arbitrary media paths are not enabled. Requests are sent
without bodies or client headers (including Cookie and Authorization).
Original query strings are discarded. The Octagon landing page keeps its
no-query public behavior. Its public query can contain only rebuilt
`design=arena5`, `tab=card|fighters|championship|history`, `mode=quick`,
`week=1…999` and `view=league` options, regardless of input order. Quick mode
uses the public league view. `tab=mine` is never sent to the origin and
instead redirects locally to the same-language public Octagon landing page.
Rules and both local Reaction routes are available; `/reaction` and
`/en/reaction` redirect only to their same-host Reaction Simple pages.
Responses cannot set cookies and upstream redirects are not passed through.
Test each allowed URL, static assets, public Octagon tabs and hard navigation
after provisioning. The mirror intentionally does not support API calls,
Next client-router data, other query-dependent views, image optimization or
login. Reaction exercises remain local-only; stats and leaderboards via API are
not mirrored. It does not strip external links from public HTML.

The Russian and English static-clicking guide share exactly three MP4s:
`bardoz-zeonlo-slow.mp4`, `cluster-tempo.mp4`, and
`donk-anticipation-clean.mp4`. The current guide fetches each complete file
near the viewport and plays a local Blob. Range requests are neither forwarded
nor served for these clips; normal seeking uses the complete local Blob.
No proxy cache or special video rate limit is added. Every uncached clip
uses its full filesize on both the origin-to-relay and relay-to-viewer links.
Playback on slow links may start only after the clip finishes downloading.
Watch egress before allowing more or larger media; do not broaden the
allowlist to a whole upload directory.

Verify that a write to a public path is denied, a private/profile/auth/Sync
path is not forwarded, and the origin receives neither authentication
headers nor cookies. Test with disposable fixture markers only, not real
credentials. Upstream connect/send/read timeouts are 5/10/20 seconds (these
are operation/inactivity bounds, not one total deadline). Public HTML reuses
the existing `general` per-address zone, with a 20-request burst and HTTP 429
when exceeded; other vhosts using `general` share the same counters. Static
assets and ACME are not limited by this mirror. A gateway 502 is expected if the configured upstream certificate
cannot be verified. Roll back by disabling the option and restoring only
the separately approved DNS change if any; existing virtual hosts are not
part of this change.
