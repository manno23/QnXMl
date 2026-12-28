#!/usr/bin/env bash
# Boot the cross-built producer/consumer demo in a diskless AArch64 QNX guest
# under QEMU and check every run. See docs/QEMU-DEMO.md.
#
#   tools/qemu-demo/run.sh [dir containing producer.exe and consumer.exe]
#
# QEMU_DEMO_TIMEOUT: seconds to wait for the guest (default 60).
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bins=${1:-$here/../../_build/default.qnx/demo}
limit=${QEMU_DEMO_TIMEOUT:-60}
runs=4

die() { printf 'qemu-demo: %s\n' "$*" >&2; exit 1; }

[[ -n ${QNX_TARGET:-} ]] || die 'QNX_TARGET is not set; source .envrc or qnxsdp-env.sh'
for t in mkifs qemu-system-aarch64; do
  command -v "$t" >/dev/null || die "$t not found on PATH"
done
for f in producer.exe consumer.exe; do
  [[ -f $bins/$f ]] || die "$bins/$f not found; run 'make target' first"
done

work=$(mktemp -d)
qemu=
cleanup() {
  if [[ -n $qemu ]]; then
    kill "$qemu" 2>/dev/null || true
    wait "$qemu" 2>/dev/null || true
  fi
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

cp "$here/demo.build" "$here/guest.sh" "$bins/producer.exe" "$bins/consumer.exe" "$work"
cd "$work"

arch=$QNX_TARGET/aarch64le
MKIFS_PATH=$work:$arch:$arch/boot/sys:$QNX_TARGET mkifs demo.build demo.ifs \
  || die 'mkifs failed'

log=$work/serial.log
: >"$log"
qemu-system-aarch64 -machine virt-4.2,accel=tcg -cpu cortex-a57 -smp 4 -m 1G \
  -kernel demo.ifs -nic none -display none -monitor none \
  -serial "file:$log" &
qemu=$!

deadline=$((SECONDS + limit))
until grep -q DEMO-DONE "$log"; do
  kill -0 "$qemu" 2>/dev/null || { cat "$log"; die 'QEMU exited early'; }
  ((SECONDS < deadline)) || { cat "$log"; die "no result after ${limit}s"; }
  sleep 0.5
done

cat "$log"
exits=$(grep -c 'exit producer=0 consumer=0' "$log" || true)
checks=$(grep -c 'FIFO order ok, checksum ok' "$log" || true)
[[ $exits -eq $runs && $checks -eq $runs ]] \
  || die "FAILED: $exits/$runs clean exits, $checks/$runs verified streams"
echo "qemu-demo: all $runs runs passed"
