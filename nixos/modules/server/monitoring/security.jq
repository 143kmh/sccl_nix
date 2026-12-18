# nft comments -> labels
[.nftables[].rule? | select(.comment != null) |
  (.comment | split(" ")) as [$device, $protocol, $port, $service] |
  .expr[].counter? | select(. != null) |
  "sccl_ingress_packets_total{device=\"\($device)\",protocol=\"\($protocol)\",port=\"\($port)\",service=\"\($service)\"} \(.packets)"
] as $metrics |
if ($metrics | length) == 0 then error("missing ingress counters") else
  ([$peers | split("\n")[] | select(length > 0) | split("\t")[1] | tonumber |
    select(. > 0 and . <= $timestamp and . >= ($timestamp - 300))] | length) as $recent |
  "# HELP sccl_ingress_packets_total Incoming TCP SYN packets or UDP datagrams before DNAT.",
  "# TYPE sccl_ingress_packets_total counter",
  $metrics[],
  "# HELP sccl_wireguard_recent_peers Peers with a handshake in the last five minutes.",
  "# TYPE sccl_wireguard_recent_peers gauge",
  "sccl_wireguard_recent_peers \($recent)",
  "# HELP sccl_security_last_success_seconds Unix time of the last successful collection.",
  "# TYPE sccl_security_last_success_seconds gauge",
  "sccl_security_last_success_seconds \($timestamp)"
end
