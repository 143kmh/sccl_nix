# Octagon Sync: loopback relay for review

Disabled by default. This adds no public listener, certificate, firewall rule, or DNS
record. It leaves the existing HTTPS listeners on port 443 untouched.

Before enabling, agree on a WireGuard peer and a /32 route to a dedicated private
HTTPS listener on the Hetzner side. That origin must present the certificate for
the test hostname, accept only the relay peer at the firewall, and expose only a
credential-free readiness path for this preflight. Do not point the relay at a
management listener or use real Sync tokens during preflight.

On the relay, with the existing proxy already enabled, set locally:

```nix
sccl.proxy.octagonSyncTestRelay = {
  enable = true;
  upstreamIPv4 = "192.0.2.10"; # Replace with the dedicated Hetzner WireGuard address.
};
```

Build the selected NixOS configuration before activation, confirm that
`ip route get <origin-ip>` uses the agreed WireGuard interface, and confirm that
`127.0.0.1:19443` is free. For a test from the relay host, substitute the approved
hostname and readiness path:

```sh
curl --noproxy '*' --fail --silent --show-error --max-time 8 \
  --connect-to sync-stage.143aim.club:443:127.0.0.1:19443 \
  https://sync-stage.143aim.club/readyz
```

The client must validate the origin's certificate; do not use `-k`. The relay
forwards TCP to one fixed upstream and does not use any private TLS keys. The
origin, not the relay, is responsible for filtering HTTP routes.

After the check, disable `sccl.proxy.octagonSyncTestRelay.enable` and rebuild,
or roll back the NixOS generation. Public ingress, port-443 routing and production
DNS are out of scope for this patch.
