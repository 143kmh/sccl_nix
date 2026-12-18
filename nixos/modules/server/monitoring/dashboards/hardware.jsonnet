local g = import 'github.com/grafana/grafonnet/gen/grafonnet-v13.0.0/main.libsonnet';
local ds = '${DS_PROMETHEUS}';
local node = '{job="node"}';
local dashboard(name, panels) =
  g.dashboard.new(name)
  + g.dashboard.withUid(name)
  + g.dashboard.withTags(['infrastructure', 'hardware'])
  + g.dashboard.withRefresh('30s')
  + g.dashboard.withTimezone('browser')
  + g.dashboard.graphTooltip.withSharedCrosshair()
  + g.dashboard.withVariables([{
    name: 'DS_PROMETHEUS', type: 'datasource', query: 'prometheus', hide: 2,
    current: { text: 'Prometheus', value: 'Prometheus' },
  }])
  + { time: { from: 'now-24h', to: 'now' } }
  + g.dashboard.withPanels(panels);
local query(expr, legend='', ref='A') =
  g.query.prometheus.new(ds, expr)
  + g.query.prometheus.withLegendFormat(legend)
  + g.query.prometheus.withRefId(ref);
local stat(id, title, expr, unit, description='') =
  g.panel.stat.new(title)
  + g.panel.stat.queryOptions.withTargets([query(expr) + { instant: true, range: false }])
  + g.panel.stat.standardOptions.withUnit(unit)
  + { id: id, description: description, gridPos: { x: (id-1)%4 * 6, y: std.floor((id-1)/4)*4, w: 6, h: 4 } };
local graph(id, title, targets, unit, x, y, description='') =
  g.panel.timeSeries.new(title)
  + g.panel.timeSeries.queryOptions.withTargets(targets)
  + g.panel.timeSeries.standardOptions.withUnit(unit)
  + { id: id, description: description, gridPos: { x: x, y: y, w: 12, h: 8 } };
local age(file) = 'time() - node_textfile_mtime_seconds{job="node",file=~"(.*/)?' + file + '[.]prom"}';
local fresh(file, seconds) = ' and on(instance) (' + age(file) + ' < ' + seconds + ')';
local joules = 'sccl_cpu_package_joules_total' + node;
local watts = 'rate(' + joules + '[1m])' + fresh('power', '60');
local energy(window) = 'increase(' + joules + '[' + window + ']) / 3600000' + fresh('power', '60');
local scope = 'cpu package only. excludes the rest of the server and power supply losses. gaps and time before collection are excluded.';
local smart(name) = 'sccl_ssd_' + name + node + fresh('smart', '900');
local io(direction) = 'increase(sccl_ssd_' + direction + '_bytes_total' + node + '[1h])' + fresh('smart', '900');
local arc(result) = 'rate(node_zfs_arc_demand_data_' + result + node + '[$__rate_interval])';
{
  'power.json': dashboard('power', [
    stat(1, 'cpu package - 1m average', watts, 'watt', scope),
    stat(2, 'energy - 24h', energy('24h'), 'kwatth', scope),
    stat(3, 'energy - 7d', energy('7d'), 'kwatth', scope),
    stat(4, 'energy - 30d', energy('30d'), 'kwatth', scope),
    graph(5, 'cpu package - power', [query(watts, '1m average')], 'watt', 0, 4, scope),
    graph(6, 'cpu package - rolling energy', [query(energy('1h'), 'last hour')], 'kwatth', 12, 4, scope),
    graph(7, 'cpu utilization', [
      query('1 - avg(rate(node_cpu_seconds_total{job="node",mode="idle"}[1m]))', 'busy'),
    ], 'percentunit', 0, 12),
    graph(8, 'collector - time since last sample', [query(age('power'), 'age')], 's', 12, 12),
  ]),
  'storage.json': dashboard('storage', [
    stat(1, 'life left - apacer smart 231', smart('life_left_percent'), 'percent',
         'vendor raw value. may disagree with the ata endurance estimate.'),
    stat(2, 'endurance used - ata', smart('endurance_used_percent'), 'percent',
         'reported independently by the drive. do not subtract this from the apacer value.'),
    stat(3, 'lifetime host reads', smart('read_bytes_total'), 'decbytes'),
    stat(4, 'lifetime host writes', smart('written_bytes_total'), 'decbytes'),
    stat(5, 'smart passed - 1 = yes', smart('smart_passed'), 'short'),
    stat(6, 'temperature', smart('temperature_celsius'), 'celsius'),
    stat(7, 'power on', smart('power_on_hours'), 'h'),
    stat(8, 'last smart sample', age('smart'), 's'),
    graph(9, 'nand - erase cycles', [
      query(smart('erase_cycles_avg'), 'average'),
      query(smart('erase_cycles_max'), 'max', 'B'),
    ], 'short', 0, 8, 'drive counters include internal flash management. host writes alone cannot measure nand wear.'),
    graph(10, 'ssd - rolling host i/o', [
      query(io('read'), 'read - last hour'),
      query(io('written'), 'written - last hour', 'B'),
    ], 'decbytes', 12, 8, 'logical sectors transferred over sata, including zfs writeback. excludes ram cache hits.'),
    graph(11, 'zfs arc - demand data reads', [
      query(arc('hits'), 'hits'),
      query(arc('misses'), 'misses', 'B'),
    ], 'ops', 0, 16, 'cache lookups, not disk operations. multiple lookups may share one disk read.'),
    graph(12, 'ssd - errors', [
      query(smart('bad_blocks'), 'new bad blocks'),
      query(smart('program_failures'), 'program failures', 'B'),
      query(smart('erase_failures'), 'erase failures', 'C'),
    ], 'short', 12, 16),
  ]),
}
