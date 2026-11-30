#!/usr/bin/env bash
#
# arm64-lease.sh - build the arm64 slice on a leased Apple Silicon macOS VM.
#
# The arm64 slice needs a Mac with current Xcode (build-arm64.sh). Where that is a
# leased VM (wiped when the lease ends, maybe no internet, builds only under /tmp),
# the job is two steps run from the Linux box:
#
#   scripts/arm64-lease.sh bundle   # any time, no VM needed: stage the bundle
#   scripts/arm64-lease.sh run      # during a lease: ship, build, fetch, wipe
#   scripts/arm64-lease.sh verify   # re-check what run fetched
#
# bundle  exports the committed tree (what the source stamp covers), pre-fetches the
#         pinned tarballs (arm64-pins.sh), a copy of source-stamp.sh and a manifest.
# run     checks the manifest on the VM, runs build-arm64.sh there offline, copies
#         the results back and ALWAYS removes the VM's /tmp work dir.
#
# Results land in <lease dir>/arm64/: alephone-arm64 (thin, ad-hoc signed),
# libSDL2-2.0.0.dylib, SOURCE-STAMP. Fuse them: copy alephone-arm64 and
# deps-arm64/libSDL2-2.0.0.dylib into build/ of the tree that built the other
# slices, and stamp-arm64/SOURCE-STAMP into build/stamp-arm64/; then
# scripts/build.sh fat and scripts/package-dmg.sh.
#
# env:
#   ARM64_LEASE_DIR  work dir (default <repo>/build/arm64-lease); big, keep it off /home
#   ARM64_VM_SSH     ssh words for the VM (default "-p 2222 admin@127.0.0.1": the
#                    tunnel a lease opens; there is no VM at all outside a lease)
#   ARM64_AUTOTOOLS  tarball from scripts/gen-autotools.sh (bundle only; required)
#   ARM64_REF        git ref to export (default HEAD); it must be the commit the
#                    other slices were built from, or build.sh fat refuses the slice
#
# Expected: 12 to 20 minutes for run on a 3-CPU VM (boost, SDL2, openal-soft and the
# engine dominate); a failed step still wipes the VM.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LEASE_DIR="${ARM64_LEASE_DIR:-$REPO_ROOT/build/arm64-lease}"
BUNDLE="$LEASE_DIR/arm64-bundle"
RESULT="$LEASE_DIR/arm64"
VM_DIR=/tmp/alephone-arm64-lease
read -r -a VM_SSH <<<"${ARM64_VM_SSH:--p 2222 admin@127.0.0.1}"
# The VM is rebuilt from a golden image per lease, so its host key never repeats.
SSH_VM=(ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "${VM_SSH[@]}")

# shellcheck source=scripts/arm64-pins.sh
. "$REPO_ROOT/scripts/arm64-pins.sh"
# shellcheck source=scripts/source-stamp-excludes.sh
. "$REPO_ROOT/scripts/source-stamp-excludes.sh"

die() { echo "arm64-lease: $*" >&2; exit 1; }
sha256_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }

# fetch_pinned <name|sha256|url> <cache dir>: keep a verified copy, never trust a cached one blindly.
fetch_pinned() {
	local name sha url dest
	IFS='|' read -r name sha url <<<"$1"
	dest="$2/$name"
	if [ -f "$dest" ] && [ "$(sha256_of "$dest")" = "$sha" ]; then return 0; fi
	curl -fsSL -o "$dest.part" "$url" || die "download failed: $url"
	[ "$(sha256_of "$dest.part")" = "$sha" ] || { rm -f "$dest.part"; die "$url is not sha256 $sha"; }
	mv "$dest.part" "$dest"
}

# The VM has no xz, so libsndfile travels as .tar.gz repacked from the verified original.
stage_sndfile() {
	local cache="$1" xz_name
	xz_name="${SNDFILE_XZ%%|*}"
	fetch_pinned "$SNDFILE_XZ" "$cache"
	[ -f "$cache/$SNDFILE_GZ" ] || xz -dc "$cache/$xz_name" | gzip -n -9 > "$cache/$SNDFILE_GZ"
}

tar_exclude_args() {
	local e
	while IFS= read -r e; do
		case "$e" in
		'') ;;
		*/) printf '%s\n' --anchored "--exclude=${e%/}" ;;
		*) printf '%s\n' --no-anchored "--exclude=$e" ;;
		esac
	done <<<"$SOURCE_STAMP_EXCLUDES"
}

cmd_bundle() {
	local ref="${ARM64_REF:-HEAD}" cache="$LEASE_DIR/vendor-cache" entry
	local tar_excludes=()
	mkdir -p "$cache"
	[ -z "$(git -C "$REPO_ROOT" status --porcelain --untracked-files=no)" ] ||
		echo "arm64-lease: WARNING: the checkout has uncommitted changes; only $ref is exported" >&2
	rm -rf "$BUNDLE" && mkdir -p "$BUNDLE/src" "$BUNDLE/vendor"

	for entry in "${ARM64_PINS[@]}"; do
		fetch_pinned "$entry" "$cache"
		cp "$cache/${entry%%|*}" "$BUNDLE/vendor/"
	done
	stage_sndfile "$cache"
	cp "$cache/$SNDFILE_GZ" "$BUNDLE/vendor/"
	cp "$("$REPO_ROOT/scripts/shared.sh" --resolve source-stamp.sh)" "$BUNDLE/vendor/source-stamp.sh"

	# Leave out exactly what the stamp leaves out, so the stamp of the export is the
	# stamp of the tree the other slices were built from. The lease scripts are in
	# the exclude list, so they are put back by hand.
	mapfile -t tar_excludes < <(tar_exclude_args)
	git -C "$REPO_ROOT" archive --format=tar "$ref" | tar -x -C "$BUNDLE/src" "${tar_excludes[@]}"
	# configure and the Makefile.in files are not committed (scripts/gen-autotools.sh makes them);
	# the other slices were built from a tree carrying the same tarball, so the stamps agree.
	[ -f "${ARM64_AUTOTOOLS:-}" ] || die "set ARM64_AUTOTOOLS to the tarball scripts/gen-autotools.sh made"
	tar -xf "$ARM64_AUTOTOOLS" -C "$BUNDLE/src"
	# shellcheck source=/dev/null
	. "$BUNDLE/vendor/source-stamp.sh"
	source_stamp_compute "$BUNDLE/src" "$SOURCE_STAMP_EXCLUDES" > "$BUNDLE/STAMP"
	for entry in build-arm64.sh build-deps-arm64.sh arm64-pins.sh; do
		git -C "$REPO_ROOT" show "$ref:scripts/$entry" > "$BUNDLE/src/scripts/$entry"
		chmod +x "$BUNDLE/src/scripts/$entry"
	done
	git -C "$REPO_ROOT" show "$ref:scripts/arm64-lease-vm.sh" > "$BUNDLE/vm-build.sh"
	chmod +x "$BUNDLE/vm-build.sh"
	(cd "$BUNDLE" && find . -type f ! -name MANIFEST.sha256 | LC_ALL=C sort |
		while IFS= read -r f; do printf '%s  %s\n' "$(sha256_of "$f")" "$f"; done > MANIFEST.sha256)
	echo "arm64-lease: bundle ready: $BUNDLE ($(du -sh "$BUNDLE" | cut -f1), $ref, stamp $(cut -c1-12 "$BUNDLE/STAMP"))"
}

cmd_run() {
	[ -f "$BUNDLE/MANIFEST.sha256" ] || die "no bundle; run: $0 bundle"
	"${SSH_VM[@]}" true 2>/dev/null || die "the VM does not answer (${VM_SSH[*]}): there is no lease right now"
	# Whatever happens next, leave nothing behind on the VM.
	trap '"${SSH_VM[@]}" "rm -rf $VM_DIR" 2>/dev/null || echo "arm64-lease: WARNING: could not wipe $VM_DIR on the VM" >&2' EXIT
	echo "arm64-lease: shipping the bundle to $VM_DIR"
	tar -C "$BUNDLE" -cf - . | "${SSH_VM[@]}" "rm -rf $VM_DIR && mkdir -p $VM_DIR && tar -xf - -C $VM_DIR"
	"${SSH_VM[@]}" "cd $VM_DIR && shasum -a 256 -c MANIFEST.sha256 >/dev/null && ./vm-build.sh"
	rm -rf "$RESULT" && mkdir -p "$RESULT"
	"${SSH_VM[@]}" "cd $VM_DIR/src/build && tar -cf - alephone-arm64 deps-arm64/libSDL2-2.0.0.dylib stamp-arm64/SOURCE-STAMP" | tar -xf - -C "$RESULT"
	cmd_verify
}

# What came back must be arm64 only, with its SDL2, from the bundle's source.
cmd_verify() {
	local archs
	archs="$("$REPO_ROOT/scripts/macho-archs.sh" "$RESULT/alephone-arm64")"
	[ "$archs" = arm64 ] || die "alephone-arm64 has slices '$archs', want 'arm64'"
	[ -f "$RESULT/deps-arm64/libSDL2-2.0.0.dylib" ] || die "deps-arm64/libSDL2-2.0.0.dylib missing"
	[ "$(tr -d '[:space:]' < "$RESULT/stamp-arm64/SOURCE-STAMP")" = "$(tr -d '[:space:]' < "$BUNDLE/STAMP")" ] ||
		die "SOURCE-STAMP differs from the bundle's"
	echo "arm64-lease: OK, arm64 slice in $RESULT (stamp $(cut -c1-12 "$BUNDLE/STAMP"))"
}

case "${1:-}" in
bundle) cmd_bundle ;;
run) cmd_run ;;
verify) cmd_verify ;;
*) sed -n '3,34p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
