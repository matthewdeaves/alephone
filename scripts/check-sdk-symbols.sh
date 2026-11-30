#!/usr/bin/env bash
# check-sdk-symbols.sh - the weak-linking gate (.claude/rules/ppc-facts.md): every
# non-weak undefined symbol in the slice must be defined by some library in its
# floor SDK (ppc: Mac OS X 10.3.9, i386: 10.4u). One 10.4-only
# symbol links fine on the build host and then dyld aborts at launch on a
# 10.3.9 G3.
#
# usage: [ARCH=ppc|i386] scripts/check-sdk-symbols.sh [binary]   (default build/alephone-$ARCH)
# Runs on a build host (it has the ppc-aware cctools nm and the SDK); claims
# one through the picker unless BUILD_HOST is set by a caller holding it.
# Static check against SDK stubs, not a launch on real hardware.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib-fleet.sh
. "$REPO_ROOT/scripts/lib-fleet.sh"
ARCH="${ARCH:-ppc}"
case "$ARCH" in
	ppc)  NM_PATH='gcc14-ppc/bin/powerpc-apple-darwin8-nm'; SDK_NAME=MacOSX10.3.9.sdk ;;
	i386) NM_PATH='oldmac/gcc14-i686/bin/i686-apple-darwin8-nm'; SDK_NAME=MacOSX10.4u.sdk
	      fleet_require_i386_hosts ;;
	*) echo "check-sdk-symbols.sh: ARCH must be ppc or i386" >&2; exit 2 ;;
esac
BIN="${1:-$REPO_ROOT/build/alephone-$ARCH}"
[ -f "$BIN" ] || { echo "check-sdk-symbols.sh: $BIN not found" >&2; exit 1; }

export BENCH_LOCK_CLAIM="${BENCH_LOCK_CLAIM:-alephone.symcheck.$$.$(date +%s)}"
fleet_acquire_build_host "alephone $ARCH symbol check"
trap fleet_release_claim EXIT

ssh $SSH_OPTS "$BUILD_HOST" 'mkdir -p ~/oldmac/alephone/symcheck'
scp $SSH_OPTS -q "$BIN" "$BUILD_HOST:oldmac/alephone/symcheck/bin"

ssh $SSH_OPTS "$BUILD_HOST" "bash -s -- $NM_PATH $SDK_NAME" << 'REMOTE_CHECK'
set -euo pipefail
NM_PATH="$1"; SDK_NAME="$2"
W=~/oldmac/alephone/symcheck
trap 'rm -rf "$W"' EXIT
NM="$HOME/$NM_PATH"
[ -x "$NM" ] || { echo "check-sdk-symbols: no nm at $NM" >&2; exit 1; }
if [ -d "/Developer/SDKs/$SDK_NAME" ]; then SDK="/Developer/SDKs/$SDK_NAME"
elif [ -d "$HOME/SDKs/$SDK_NAME" ]; then SDK="$HOME/SDKs/$SDK_NAME"
else echo "check-sdk-symbols: no $SDK_NAME" >&2; exit 1; fi

# Every symbol any library in the SDK defines (a superset of what is
# linked; the question here is only "does it exist on 10.3.9 at all").
find "$SDK/usr/lib" "$SDK/System/Library/Frameworks" -type f \( -name '*.dylib' -o -perm -u+x \) 2>/dev/null |
	while read -r lib; do "$NM" -gU "$lib" 2>/dev/null; done |
	awk 'NF >= 3 {print $NF}' | sort -u > "$W/defined"

"$NM" -m "$W/bin" | awk '/\(undefined\)/ && !/weak external/ {
	for (i = 1; i < NF; i++) if ($i == "external") { print $(i + 1); break } }' | sort -u > "$W/strong"
weak=$("$NM" -m "$W/bin" | awk '/\(undefined\) weak external/ { n++ } END { print n + 0 }')
missing=$(comm -23 "$W/strong" "$W/defined")

echo "check-sdk-symbols: $(wc -l < "$W/strong" | tr -d ' ') strong undefined, $weak weak, against $(wc -l < "$W/defined" | tr -d ' ') SDK symbols ($SDK)"
if [ -n "$missing" ]; then
	echo "check-sdk-symbols: FAIL -- not in $SDK_NAME:" >&2
	echo "$missing" | sed 's/^/  /' >&2
	exit 1
fi
echo "check-sdk-symbols: PASS"
REMOTE_CHECK
