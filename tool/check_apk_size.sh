#!/usr/bin/env bash
# Elite-perf APK gate: size budget + arm64-v8a-only native code.
#
# Usage: tool/check_apk_size.sh <apk-path> [max-mib]
#   max-mib defaults to $APK_MAX_MIB or 120 (profile trial budget;
#   calibrate down once the first elite-trial CI run reports the
#   real size — the point is catching regressions, not guessing).
#
# Fails (exit 1) when: the APK is missing, exceeds the budget, or
# contains native libraries for any ABI other than arm64-v8a.
# Prints size + SHA-256 either way so CI logs carry the measurement.
set -euo pipefail

apk="${1:?usage: check_apk_size.sh <apk-path> [max-mib]}"
max_mib="${2:-${APK_MAX_MIB:-120}}"

if [[ ! -f "$apk" ]]; then
  echo "APK GATE FAIL: not found: $apk" >&2
  exit 1
fi

size_bytes=$(stat -c%s "$apk" 2>/dev/null || stat -f%z "$apk")
size_mib=$(awk -v b="$size_bytes" 'BEGIN { printf "%.1f", b / 1048576 }')
echo "APK: $apk"
echo "Size: ${size_bytes} bytes (${size_mib} MiB), budget ${max_mib} MiB"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$apk"
fi

fail=0
if awk -v s="$size_mib" -v m="$max_mib" 'BEGIN { exit !(s > m) }'; then
  echo "APK GATE FAIL: ${size_mib} MiB exceeds budget ${max_mib} MiB" >&2
  fail=1
fi

# ABI check: every lib/<abi>/ entry must be arm64-v8a.
if command -v unzip >/dev/null 2>&1; then
  abis=$(unzip -l "$apk" | awk '{print $4}' \
    | grep -E '^lib/[^/]+/' | cut -d/ -f2 | sort -u || true)
  echo "Native ABIs in APK: ${abis:-<none>}"
  for abi in $abis; do
    if [[ "$abi" != "arm64-v8a" ]]; then
      echo "APK GATE FAIL: unexpected ABI '$abi' (arm64-v8a only)" >&2
      fail=1
    fi
  done
else
  echo "APK GATE WARN: unzip not available, ABI check skipped" >&2
fi

if [[ "$fail" -ne 0 ]]; then
  exit 1
fi
echo "APK GATE PASS"
