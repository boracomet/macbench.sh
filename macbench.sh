#!/usr/bin/env bash
# MacBench - macOS system info, disk write benchmark, network speedtest (Homebrew speedtest-cli)
set -euo pipefail

readonly VERSION="v2026-05-12"
# Raw install URL (see https://github.com/boracomet/macbench.sh )
readonly MACBENCH_INSTALL_URL='https://raw.githubusercontent.com/boracomet/macbench.sh/main/macbench.sh'

# --- Colors: same sequences as Teddysun bench.sh ---
_red() { printf '\033[0;31;31m%b\033[0m' "$1"; }
_green() { printf '\033[0;31;32m%b\033[0m' "$1"; }
_yellow() { printf '\033[0;31;33m%b\033[0m' "$1"; }
_blue() { printf '\033[0;31;36m%b\033[0m' "$1"; }
_dim() { printf '\033[2m%b\033[0m' "$1"; }

# Label column width (compact; aligns colons and values)
readonly _LBL_W=16

next() {
  printf '\n'
  printf '%-70s\n' "-" | sed 's/[[:space:]]/-/g'
  printf '\n'
}

section_plain() {
  printf '\n'
  printf ' %b\n' "$(_green "-- $1 --")"
  printf '\n'
}

# Dim label column + value (value may contain % from color helpers)
_row() {
  printf ' \033[2m%-*s\033[0m : %b\n' "$_LBL_W" "$1" "$2"
}

die() { _red "$*\n" >&2; exit 1; }

_yellow_stderr() { printf '\033[0;31;33m%b\033[0m' "$1" >&2; }

require_darwin() {
  [[ "$(uname -s)" == "Darwin" ]] || die "This script requires macOS (Darwin)."
}

require_brew() {
  if command -v brew &>/dev/null; then
    return 0
  fi
  printf '\n' >&2
  _yellow_stderr "Warning: Homebrew is not installed.\n\n"
  _yellow_stderr "MacBench needs Homebrew to install speedtest-cli. Install Homebrew from the official site, then run this script again.\n\n"
  _yellow_stderr "  Official site:  https://brew.sh\n"
  _yellow_stderr "  Documentation: https://docs.brew.sh/Installation\n\n"
  die "Homebrew is required. Exiting."
}

ensure_speedtest_cli() {
  if command -v speedtest-cli &>/dev/null; then
    return 0
  fi
  _yellow "Installing speedtest-cli via Homebrew...\n"
  HOMEBREW_NO_AUTO_UPDATE=1 brew install speedtest-cli
}

sysctl_n() {
  local k=$1
  sysctl -n "$k" 2>/dev/null || true
}

cpu_model() {
  local s
  s=$(sysctl_n machdep.cpu.brand_string)
  if [[ -z "$s" || "$s" == "unknown" ]]; then
    sysctl_n hw.model
  else
    printf '%s' "$s"
  fi
}

cpu_cores() {
  sysctl_n hw.logicalcpu
}

aes_status_plain() {
  local v
  v=$(sysctl_n hw.optional.aes)
  if [[ "$v" == "1" ]]; then
    printf '%b' '\xe2\x9c\x93 Enabled'
  elif [[ "$(uname -m)" == "arm64" ]]; then
    printf '%b' '\xe2\x9c\x93 Hardware (ARM64)'
  else
    printf '%s' 'n/a'
  fi
}

vmx_status_plain() {
  local m vtx
  m=$(uname -m)
  if [[ "$m" == "arm64" ]]; then
    printf '%s' 'N/A (Apple Silicon)'
    return 0
  fi
  vtx=$(sysctl_n hw.optional.vtx)
  if [[ "$vtx" == "1" ]]; then
    printf '%b' '\xe2\x9c\x93 Enabled'
  else
    printf '%b' '\xe2\x9c\x97 Disabled'
  fi
}

disk_sizes_plain() {
  local kbf kbf_used
  read -r kbf kbf_used _ < <(df -k / | awk 'NR==2 { print $2, $3, $4 }')
  local total_gb used_gb
  total_gb=$(awk -v k="$kbf" 'BEGIN { printf "%.1f", k / 1024 / 1024 }')
  used_gb=$(awk -v k="$kbf_used" 'BEGIN { printf "%.1f", k / 1024 / 1024 }')
  printf '%s\n%s' "$total_gb" "$used_gb"
}

vm_stat_field() {
  local key=$1
  vm_stat 2>/dev/null | awk -v k="$key" '
    $0 ~ k {
      n = $NF; gsub("\\.", "", n);
      if (n ~ /^[0-9]+$/) print n; else print 0
    }'
}

ram_sizes_plain() {
  local total pagesize
  total=$(sysctl_n hw.memsize)
  pagesize=$(sysctl_n hw.pagesize)
  [[ -n "$total" && -n "$pagesize" ]] || { printf 'n/a\n'; return; }

  local wired active compressed pages_used
  wired=$(vm_stat_field '^Pages wired down:')
  active=$(vm_stat_field '^Pages active:')
  compressed=$(vm_stat_field 'Pages occupied by compressor')
  wired=${wired:-0}
  active=${active:-0}
  compressed=${compressed:-0}
  pages_used=$((wired + active + compressed))
  local used_bytes total_gb used_gb
  used_bytes=$((pages_used * pagesize))
  total_gb=$(awk -v b="$total" 'BEGIN { printf "%.1f", b / 1024 / 1024 / 1024 }')
  used_gb=$(awk -v b="$used_bytes" 'BEGIN { printf "%.1f", b / 1024 / 1024 / 1024 }')
  printf '%s\n%s' "$total_gb" "$used_gb"
}

uptime_pretty() {
  uptime | awk '{
    sub(/^.*[Uu]p[[:space:]]+/, "");
    sub(/,[[:space:]]*[0-9]+[[:space:]]+users?.*/, "");
    sub(/[[:space:]]+load averages:.*/, "");
    gsub(/^[[:space:]]+|[[:space:]]+$/, "");
    print
  }'
}

load_avg() {
  sysctl -n vm.loadavg 2>/dev/null | tr -d '{}' | xargs | awk '{ print $1 ", " $2 ", " $3 }'
}

os_string() {
  printf '%s %s' "$(sw_vers -productName 2>/dev/null)" "$(sw_vers -productVersion 2>/dev/null)"
}

arch_label() {
  local m
  m=$(uname -m)
  printf '%s (64 Bit)' "$m"
}

tcp_cc() {
  printf '%s' "n/a (not exposed via sysctl on macOS)"
}

virtualization_guess() {
  local hv prod
  hv=$(sysctl_n kern.hv_support)
  prod=$(sysctl_n hw.model)
  if [[ "$(uname -m)" == "arm64" ]]; then
    if echo "$prod" | grep -qi virtual; then
      printf 'Virtual (guest)'
    elif [[ "$hv" == "1" ]]; then
      printf 'Apple Silicon (HV capable)'
    else
      printf 'Physical / Apple Silicon'
    fi
    return 0
  fi
  if [[ "$hv" == "1" ]]; then
    printf 'Hardware (HV host-capable)'
  else
    printf 'Physical'
  fi
}

geo_json_fetch() {
  curl -fsS --max-time 8 --connect-timeout 5 'https://ipinfo.io/json' 2>/dev/null || true
}

ipv4v6_online_string() {
  local v4 v6 a b
  v4=$(curl -fsS --max-time 5 --connect-timeout 3 https://api.ipify.org 2>/dev/null || true)
  if [[ -n "$v4" ]]; then
    a=$(_green '\xe2\x9c\x93 Online')
  else
    v4=$(curl -fsS --max-time 5 --connect-timeout 3 https://api64.ipify.org 2>/dev/null || true)
    if [[ -n "$v4" ]] && [[ "$v4" == *:* ]]; then
      a=$(_green '\xe2\x9c\x93 Online')
    else
      a=$(_red '\xe2\x9c\x97 Offline')
    fi
  fi
  v6=$(curl -fsS --max-time 5 --connect-timeout 3 https://api6.ipify.org 2>/dev/null || true)
  if [[ -n "$v6" ]]; then
    b=$(_green '\xe2\x9c\x93 Online')
  else
    b=$(_red '\xe2\x9c\x97 Offline')
  fi
  printf '%s / %s' "$a" "$b"
}

parse_geo() {
  local json=$1 field=$2
  printf '%s' "$json" | tr -d '\n' | sed -n "s/.*\"${field}\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -1
}

run_dd_write_mb() {
  local out=$1 size_mb=$2
  local bs=1048576
  local line bps
  line=$(dd if=/dev/zero "of=$out" bs="$bs" count="$size_mb" conv=sync 2>&1 | tail -n 1)
  rm -f "$out"
  bps=$(printf '%s' "$line" | sed -n 's/.*secs (\([0-9][0-9]*\) bytes\/sec).*/\1/p')
  if [[ -z "$bps" ]]; then
    printf '0'
    return 1
  fi
  awk -v b="$bps" 'BEGIN { printf "%.1f", b/1024/1024 }'
}

io_benchmark() {
  local i sum=0 n=3 size_mb=${MACBENCH_IO_MB:-256}
  local ord
  section_plain "I/O Speed"
  _row "dd (info)" "$(_yellow "${size_mb} MB x ${n} runs -> /tmp")"
  printf '\n'
  for i in 1 2 3; do
    case $i in
      1) ord='1st run' ;;
      2) ord='2nd run' ;;
      3) ord='3rd run' ;;
    esac
    local tmp mb
    tmp=$(mktemp /tmp/macbench.XXXXXX)
    mb=$(run_dd_write_mb "$tmp" "$size_mb" || printf '0')
    _row "I/O (${ord})" "$(_yellow "${mb} MB/s")"
    sum=$(awk -v a="$sum" -v b="$mb" 'BEGIN { print a + b }')
  done
  local avg
  avg=$(awk -v s="$sum" -v n="$n" 'BEGIN { printf "%.1f", s/n }')
  _row "I/O (average)" "$(_yellow "${avg} MB/s")"
  printf '\n'
}

speedtest_parse_json() {
  printf '%s' "$1" | python3 -c 'import json,sys
try:
    j=json.load(sys.stdin)
except Exception:
    sys.exit(2)
print(float(j.get("ping") or 0))
print(float(j.get("download") or 0))
print(float(j.get("upload") or 0))
'
}

speedtest_row() {
  local name=$1
  local json
  json=$(speedtest-cli --json --timeout 35 --secure 2>&1) || true
  if [[ -z "$json" || "$json" != \{* ]]; then
    _red "speedtest-cli failed: ${json:-no output}\n"
    return 1
  fi
  local stats ping down up up_s down_s lat_s
  if ! stats=$(speedtest_parse_json "$json"); then
    _red "speedtest-cli: invalid JSON\n"
    return 1
  fi
  ping=$(printf '%s' "$stats" | sed -n '1p')
  down=$(printf '%s' "$stats" | sed -n '2p')
  up=$(printf '%s' "$stats" | sed -n '3p')
  down_s=$(awk -v d="$down" 'BEGIN { printf "%.2f Mbps", d/1e6 }')
  up_s=$(awk -v u="$up" 'BEGIN { printf "%.2f Mbps", u/1e6 }')
  lat_s=$(awk -v p="$ping" 'BEGIN { printf "%.2f ms", p }')
  # Same column colors as bench.sh speed_test(): Nodename Y, Upload G, Download R, Latency Cyan
  printf '  \033[0;33m%-18s\033[0;32m%-18s\033[0;31m%-20s\033[0;36m%-12s\033[0m\n' " ${name}" "${up_s}" "${down_s}" "${lat_s}"
}

speedtest_header() {
  # Same column widths as speedtest_row (18+18+20+12); dim labels, no extra glyph gutter
  printf '  %b\n' "$(_dim "$(printf '%-18s%-18s%-20s%-12s' ' Node name' 'Upload' 'Download' 'Latency')")"
}

network_table() {
  section_plain "Network Speedtest"
  speedtest_header
  printf '\n'
  speedtest_row 'Speedtest.net' || true
  printf '\n'
}

print_header() {
  printf '\n'
  printf ' %b\n' "$(_green 'MacBench')"
  printf ' %b\n' "$(_dim 'macOS - system benchmark')"
  printf '\n'
  printf ' %b  %b %b %b\n' "$(_dim 'Created by')" "$(_green 'Bora')" "$(_green 'Ata')" "$(_green 'Turkoglu')"
  printf '\n'
  _row "Version" "$(_green "$VERSION")"
  _row "Usage" "$(_red "curl -Lso- ${MACBENCH_INSTALL_URL} | bash")"
  next
}

print_geo_info() {
  local geo org city region country loc_line
  geo=$(geo_json_fetch)
  org=$(parse_geo "$geo" org)
  city=$(parse_geo "$geo" city)
  region=$(parse_geo "$geo" region)
  country=$(parse_geo "$geo" country)
  if [[ -n "$city" && -n "$country" ]]; then
    loc_line="${city} / ${country}"
  elif [[ -n "$country" ]]; then
    loc_line="$country"
  else
    loc_line=""
  fi

  section_plain "Network & location"
  if [[ -n "$org" ]]; then
    _row "Organization" "$(_blue "$org")"
  fi
  if [[ -n "$loc_line" ]]; then
    _row "Location" "$(_blue "$loc_line")"
  fi
  if [[ -n "$region" ]]; then
    _row "Region" "$(_yellow "$region")"
  fi
  if [[ -z "$org" ]]; then
    _row "ISP lookup" "$(_red "No ISP detected")"
  fi
  printf '\n'
}

print_system_info() {
  section_plain 'System Information'
  _row "CPU Model" "$(_blue "$(cpu_model)")"
  _row "CPU Cores" "$(_blue "$(cpu_cores)")"

  local aes_p vmx_p
  aes_p=$(aes_status_plain)
  if [[ "$aes_p" == *Enabled* ]] || [[ "$aes_p" == *ARM64* ]]; then
    _row "AES / crypto" "$(_green "$aes_p")"
  elif [[ "$aes_p" == 'n/a' ]]; then
    _row "AES / crypto" "$(_yellow "$aes_p")"
  else
    _row "AES / crypto" "$(_red "$aes_p")"
  fi

  vmx_p=$(vmx_status_plain)
  if [[ "$vmx_p" == *'N/A'* ]]; then
    _row "VM-x / AMD-V" "$(_yellow "$vmx_p")"
  elif [[ "$vmx_p" == *Enabled* ]]; then
    _row "VM-x / AMD-V" "$(_green "$vmx_p")"
  else
    _row "VM-x / AMD-V" "$(_red "$vmx_p")"
  fi

  local d_total d_used
  d_total=$(disk_sizes_plain | sed -n '1p')
  d_used=$(disk_sizes_plain | sed -n '2p')
  if [[ -n "$d_total" && -n "$d_used" ]]; then
    _row "Total Disk" "$(_yellow "${d_total} GB") $(_blue "(${d_used} GB used)")"
  else
    _row "Total Disk" "$(_blue "n/a")"
  fi

  local r_total r_used
  r_total=$(ram_sizes_plain | sed -n '1p')
  r_used=$(ram_sizes_plain | sed -n '2p')
  if [[ -n "$r_total" && "$r_total" != "n/a" && -n "$r_used" ]]; then
    _row "Total RAM" "$(_yellow "${r_total} GB") $(_blue "(~${r_used} GB in use*)")"
  else
    _row "Total RAM" "$(_blue "n/a")"
  fi
  _row "Note (RAM)" "$(_yellow '~in use: wired+active+compressed pages; approximate.')"

  _row "System uptime" "$(_blue "$(uptime_pretty)")"
  _row "Load average" "$(_blue "$(load_avg)")"
  _row "OS" "$(_blue "$(os_string)")"
  _row "Architecture" "$(_blue "$(arch_label)")"
  _row "Kernel" "$(_blue "$(uname -r)")"
  _row "TCP congestion" "$(_yellow "$(tcp_cc)")"
  _row "Virtualization" "$(_blue "$(virtualization_guess)")"
  _row "IPv4 / IPv6" "$(ipv4v6_online_string)"
  printf '\n'
}

main() {
  require_darwin
  require_brew
  ensure_speedtest_cli
  print_header
  print_system_info
  print_geo_info
  next
  io_benchmark
  next
  network_table
}

main "$@"
