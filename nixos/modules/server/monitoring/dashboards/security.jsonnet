local g = import 'github.com/grafana/grafonnet/gen/grafonnet-v13.0.0/main.libsonnet';
local prom = '${DS_PROMETHEUS}';
local loki = '${DS_LOKI}';
local age = 'time() - sccl_security_last_success_seconds{job="node"}';
local fresh = ' and on(instance) (' + age + ' < 60)';
local metric(expr, legend, ref='A') =
  g.query.prometheus.new(prom, expr)
  + g.query.prometheus.withLegendFormat(legend)
  + g.query.prometheus.withRefId(ref);
local events(unit, pattern, legend, ref='A') =
  local stream = '{host="laeradr",source="host",unit="' + unit + '.service"} |~ `' + pattern + '`';
  g.query.loki.new(loki, 'sum(count_over_time(' + stream + ' [5m]))')
  + g.query.loki.withLegendFormat(legend)
  + g.query.loki.withQueryType('range')
  + g.query.loki.withRefId(ref);
local panel(id, title, targets, unit='short', description='') =
  g.panel.timeSeries.new(title)
  + g.panel.timeSeries.queryOptions.withTargets(targets)
  + g.panel.timeSeries.standardOptions.withUnit(unit)
  + {
    id: id,
    description: description,
    gridPos: { x: (id-1) % 2 * 12, y: std.floor((id-1)/2) * 8, w: 12, h: 8 },
  };
local ingress(protocol) =
  metric('rate(sccl_ingress_packets_total{job="node",device=~"$interface",protocol="' +
         protocol + '"}[$__rate_interval])' + fresh, '{{service}} :{{port}} - {{device}}');
local traffic(direction) =
  'rate(node_network_' + direction + '_bytes_total{job="node",device="wg0"}[$__rate_interval])';
local gaps = 'gaps can mean no matches or missing journal data. check the logs dashboard for coverage.';

g.dashboard.new('security')
+ g.dashboard.withUid('security')
+ g.dashboard.withTags(['infrastructure', 'security'])
+ g.dashboard.withRefresh('30s')
+ g.dashboard.withTimezone('browser')
+ g.dashboard.graphTooltip.withSharedCrosshair()
+ { time: { from: 'now-6h', to: 'now' } }
+ g.dashboard.withVariables([
  { name: 'DS_PROMETHEUS', hide: 2, type: 'datasource', query: 'prometheus', current: { text: 'Prometheus', value: 'Prometheus' } },
  { name: 'DS_LOKI', hide: 2, type: 'datasource', query: 'loki', current: { text: 'Loki', value: 'Loki' } },
  {
    name: 'interface', label: 'ingress interface', type: 'query',
    datasource: { type: 'prometheus', uid: prom },
    query: 'label_values(sccl_ingress_packets_total{job="node"}, device)',
    refresh: 1, multi: true, includeAll: true, allValue: '.+',
    current: { text: 'all', value: '$__all' },
  },
])
+ g.dashboard.withPanels([
  panel(1, 'tcp - incoming syn/s', [ingress('tcp')], 'pps',
        'before dnat and firewall filtering. includes retries. the physical interface sees lan and router forwards.'),
  panel(2, 'udp - incoming datagrams/s', [ingress('udp')], 'pps',
        'includes vpn transport on the uplink and decrypted udp on wg0. packet counts do not measure logins.'),
  panel(3, 'wireguard - tunnel traffic', [
    metric(traffic('receive'), 'received'),
    metric(traffic('transmit'), 'sent', 'B'),
  ], 'Bps'),
  panel(4, 'wireguard - peers with handshake in last 5m', [
    metric('sccl_wireguard_recent_peers{job="node"}' + fresh, 'recent peers'),
  ], 'short', 'idle peers may have no recent handshake. wireguard does not report invalid handshakes.'),
  panel(5, 'ssh - authentication events / 5m', [
    events('sshd', '^Accepted ', 'accepted'),
    events('sshd', '^Failed ', 'failed', 'B'),
    events('sshd', '^Invalid user ', 'invalid user', 'C'),
  ], 'short', 'invalid users may also trigger a failed authentication. ' + gaps),
  panel(6, 'fail2ban - ssh actions / 5m', [
    events('fail2ban', @'\[sshd\] +Ban ', 'ban'),
    events('fail2ban', @'\[sshd\] +Unban ', 'unban', 'B'),
  ], 'short', gaps),
  panel(7, 'web - suspected probes / 5m', [
    events('nginx', '^sccl_probe=env$', '.env'),
    events('nginx', '^sccl_probe=git$', '.git', 'B'),
    events('nginx', '^sccl_probe=wordpress$', 'wordpress', 'C'),
  ], 'short', 'selected paths, counted per request. legitimate requests may match. ' + gaps),
  panel(8, 'collector - time since last success', [metric(age, 'age')], 's',
        'at 60 seconds the port and peer panels stop showing stale data. check sccl-security-metrics.service.'),
])
