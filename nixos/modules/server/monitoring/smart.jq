def attr($id):
  .ata_smart_attributes.table[] | select(.id == $id) | .raw.value;
def bytes($offset):
  .logical_block_size as $size |
  .ata_device_statistics.pages[] | select(.number == 1) | .table[] |
  select(.offset == $offset and .flags.valid) | .value * $size;
def metric($name; $value):
  $value | numbers | "sccl_ssd_\($name) \(.)";

if .model_name != "Apacer AS350 1TB" then error("unknown smart layout") else
  metric("smart_passed"; if .smart_status.passed then 1 else 0 end),
  metric("temperature_celsius"; .temperature.current),
  metric("power_on_hours"; .power_on_time.hours),
  metric("life_left_percent"; attr(231) | select(. >= 0 and . <= 100)),
  metric("endurance_used_percent"; .endurance_used.current_percent),
  metric("erase_cycles_avg"; attr(164)),
  metric("erase_cycles_max"; attr(163)),
  metric("bad_blocks"; attr(166)),
  metric("program_failures"; attr(171)),
  metric("erase_failures"; attr(172)),
  metric("read_bytes_total"; bytes(40)),
  metric("written_bytes_total"; bytes(24))
end
