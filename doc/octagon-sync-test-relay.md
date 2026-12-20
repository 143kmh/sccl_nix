# Octagon Sync: loopback relay for review

Disabled by default. This adds no public listener, certificate, firewall rule, or DNS
record. Existing Nginx listeners, including port 443, are unchanged. The private
loopback socket starts at most eight short-lived relay processes at a time.

Before enabling, agree on an isolated WireGuard peer and a /32 route on `wg0` to
the dedicated Hetzner HTTPS listener. Apply the reciprocal peer on Hetzner and
bind its listener to the WireGuard address; allow only the relay peer at the
origin firewall. The origin must present the test hostname's certificate and
serve only the credential-free readiness endpoint, returning HTTP 204. Do not
use production Sync tokens or point the relay at a management listener.

The `laeradr` host profile imports the relay through its existing proxy module
and already wires its enable flag to the optional upstream address. After adding
the agreed peer and its exact /32 route to `sccl.wireguard.peers`, set
`sccl.proxy.octagonSyncTestRelay.upstreamIPv4` to the corresponding private
Hetzner address in the host configuration. The checked-in value remains null
until a real peer and address are agreed. The build rejects an enabled relay
without exactly one configured peer for that /32.

Build the selected NixOS configuration before activation. Check that
`ip -4 route get <origin-ip>` selects `wg0`, the correct /32 belongs to the
dedicated peer in `wg show wg0 allowed-ips`, and `127.0.0.1:19443` is free. The
relay binds every outbound socket to `wg0` before opening a connection, so
failure to bind or route does not fall back to another network interface.

On the relay host, substitute the approved hostname and readiness path. This
checks the origin certificate and requires exactly HTTP 204, without following
redirects or reading a local curl config:

```sh
status="$(curl --disable --noproxy '*' --fail --silent --show-error --max-time 8 \
  --connect-to sync-stage.143aim.club:443:127.0.0.1:19443 \
  --output /dev/null --write-out '%{http_code}' \
  https://sync-stage.143aim.club/readyz)" && test "$status" = 204
```

Do not disable TLS verification. The relay transports raw TCP to one fixed
upstream; only the origin has the TLS private keys and filters HTTP routes.

After the check, disable `sccl.proxy.octagonSyncTestRelay.enable` and rebuild,
or roll back the NixOS generation. Public ingress, port-443 routing and production
DNS are out of scope for this patch.
