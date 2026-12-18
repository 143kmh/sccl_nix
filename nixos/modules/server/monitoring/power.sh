set -euo pipefail
rapl=$1
dir=$2
[[ $(<"$rapl/name") == package-0 ]]
raw=$(<"$rapl/energy_uj")
max=$(<"$rapl/max_energy_range_uj")
now=$(date +%s)
[[ $raw =~ ^[0-9]+$ && $max =~ ^[1-9][0-9]*$ ]]

total=0
if [[ -f $dir/power.state ]]; then
  read -r prev last total < "$dir/power.state"
  # rapl wraps. skip long gaps
  if (( now >= last && now - last < 120 )); then
    delta=$((raw - prev))
    if (( delta < 0 )); then delta=$((delta + max)); fi
    total=$((total + delta))
  fi
fi

echo "$raw $now $total" > "$dir/power.state.tmp"
mv "$dir/power.state.tmp" "$dir/power.state"
{
  echo '# HELP sccl_cpu_package_joules_total CPU package energy in joules.'
  echo '# TYPE sccl_cpu_package_joules_total counter'
  printf 'sccl_cpu_package_joules_total %d.%06d\n' "$((total / 1000000))" "$((total % 1000000))"
} > "$dir/power.tmp"
mv "$dir/power.tmp" "$dir/power.prom"
