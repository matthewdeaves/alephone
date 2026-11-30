#!/bin/sh
# Runs ON the leased VM, from the bundle root (shipped as vm-build.sh by
# arm64-lease.sh). Offline: every input is in ./vendor. Builds only under the
# directory it was unpacked in, which the caller wipes.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
ALEPHONE_ARM64_VENDOR="$HERE/vendor"
ALEPHONE_ARM64_PREFIX="$HERE/prefix"
ALEPHONE_SOURCE_STAMP_SH="$HERE/vendor/source-stamp.sh"
export ALEPHONE_ARM64_VENDOR ALEPHONE_ARM64_PREFIX ALEPHONE_SOURCE_STAMP_SH

[ "$(uname -m)" = arm64 ] || { echo "vm-build: not an Apple Silicon Mac ($(uname -m))" >&2; exit 1; }
cd "$HERE/src"
scripts/build-arm64.sh

# The stamp build-arm64.sh wrote must be the one the bundle was exported at.
# shellcheck source=/dev/null
. "$ALEPHONE_SOURCE_STAMP_SH"
want="$(tr -d '[:space:]' < "$HERE/STAMP")"
got="$(source_stamp_read build/stamp-arm64)"
[ "$got" = "$want" ] || { echo "vm-build: stamp $got, bundle says $want" >&2; exit 1; }
echo "vm-build: OK (stamp $(echo "$want" | cut -c1-12))"
