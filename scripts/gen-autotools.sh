#!/usr/bin/env bash
# gen-autotools.sh - make the autotools output the cross builds need, on a Linux box with docker.
# configure, Makefile.in, aclocal.m4 and friends are not committed and the Macs have no recent
# autoconf, so build.sh and arm64-lease.sh take them from a tarball made here.
# usage: scripts/gen-autotools.sh <out.tar>    (the tracked tree at HEAD is configured in a throwaway copy)
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$(realpath -m "${1:?usage: $0 <out.tar>}")"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
git -C "$REPO_ROOT" archive --format=tar HEAD | tar -x -C "$WORK"
docker run --rm --init --network host -v "$WORK:/w" -w /w ubuntu:24.04 bash -c '
	apt-get update -qq >/dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
		autoconf automake libtool autoconf-archive pkgconf >/dev/null &&
	autoreconf -i >/dev/null 2>&1 && rm -rf autom4te.cache && chown -R "$0:$1" /w' "$(id -u)" "$(id -g)"
# the files autoreconf added: everything not in the archive
(cd "$WORK" && git -C "$REPO_ROOT" -c core.quotepath=off ls-tree -r --name-only HEAD | LC_ALL=C sort > "$WORK.tracked" &&
	find . -type f | sed 's|^\./||' | LC_ALL=C sort | LC_ALL=C comm -13 "$WORK.tracked" - | tar -cf "$OUT" -T -)
rm -f "$WORK.tracked"
echo "gen-autotools: $OUT ($(tar -tf "$OUT" | wc -l) files)"
