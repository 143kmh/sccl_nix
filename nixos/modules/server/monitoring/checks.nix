{ pkgs, prompp }:
{
  monitoring-security = pkgs.runCommand "monitoring-security-check" {
    nativeBuildInputs = [ pkgs.jq prompp ];
  } ''
    printf 'key1\t900\nkey2\t699\nkey3\t0\n' > peers
    collect() {
      jq -er --argjson timestamp 1000 --rawfile peers peers -f ${./security.jq}
    }
    echo '{"nftables":[{"rule":{"comment":"wg0 tcp 22 ssh","expr":[{"counter":{"packets":42}}]}}]}' | collect > metrics
    grep -Fx 'sccl_wireguard_recent_peers 1' metrics
    grep -Fx 'sccl_ingress_packets_total{device="wg0",protocol="tcp",port="22",service="ssh"} 42' metrics
    if grep -q key metrics; then exit 1; fi
    promtool check metrics < metrics
    if echo '{"nftables":[]}' | collect 2>/dev/null; then exit 1; fi
    touch "$out"
  '';

  monitoring-alerts = pkgs.runCommand "monitoring-alerts-check" {
    nativeBuildInputs = [ prompp ];
  } ''
    cp ${./alerts.yml} alerts.yml
    cp ${./alerts.test.yml} alerts.test.yml
    promtool check rules alerts.yml
    promtool test rules alerts.test.yml
    touch "$out"
  '';

}
