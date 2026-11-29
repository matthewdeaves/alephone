#!/bin/bash
# tests/test-tooling.sh - fixture tests for the old-Mac build tooling; needs no Mac, no ssh.
# usage: tests/test-tooling.sh   (exit 0 = all pass)
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fails=0
ok()   { echo "ok   $1"; }
bad()  { echo "FAIL $1"; fails=$((fails + 1)); }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: want '$3' got '$2'"; fi; }

# Mach-O fixtures: header bytes only (magic, cputype, cpusubtype).
printf '\xfe\xed\xfa\xce\0\0\0\x12\0\0\0\x09' > "$TMP/ppc750"
printf '\xcf\xfa\xed\xfe\x07\0\0\x01\x03\0\0\0' > "$TMP/x86_64"
# fat: magic, 2 archs, then {cputype, subtype, offset, size, align} each: ppc7400 (18/10), i386 (7/3)
printf '\xca\xfe\xba\xbe\0\0\0\x02\0\0\0\x12\0\0\0\x0a\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x07\0\0\0\x03\0\0\0\0\0\0\0\0\0\0\0\0' > "$TMP/fat"
printf 'not a macho file' > "$TMP/text"

eq "macho-archs thin ppc750"  "$("$ROOT/scripts/macho-archs.sh" "$TMP/ppc750")" "ppc750"
eq "macho-archs thin x86_64"  "$("$ROOT/scripts/macho-archs.sh" "$TMP/x86_64")" "x86_64"
eq "macho-archs fat"          "$("$ROOT/scripts/macho-archs.sh" "$TMP/fat")" "ppc7400 i386"
if "$ROOT/scripts/macho-archs.sh" "$TMP/text" >/dev/null 2>&1; then bad "macho-archs rejects text"; else ok "macho-archs rejects text"; fi
if "$ROOT/scripts/macho-archs.sh" "$TMP/missing" >/dev/null 2>&1; then bad "macho-archs rejects missing file"; else ok "macho-archs rejects missing file"; fi

# Argument parsing: build.sh stops at usage before touching any host.
if out="$("$ROOT/scripts/build.sh" 2>&1)"; then bad "build.sh no-arg fails"; else
	case "$out" in *usage*) ok "build.sh no-arg prints usage" ;; *) bad "build.sh no-arg prints usage: $out" ;; esac
fi

# Exclude lists: the hash list and the rsync flags come from one list.
# source-stamp.sh is a shared script fetched from the private build-host repo
# at the pinned shared-vN. Without that checkout (public CI) these cells are
# printed as SKIP with the reason; they are never counted as passes.
skipped=0
if stamp="$("$ROOT/scripts/shared.sh" --resolve source-stamp.sh 2>/dev/null)" && [ -f "$stamp" ]; then
# shellcheck source=/dev/null # fetched at the pinned shared-vN
. "$stamp"
# shellcheck disable=SC1091
. "$ROOT/scripts/source-stamp-excludes.sh"
flags="$(source_stamp_rsync_excludes "$SOURCE_STAMP_EXCLUDES")"
for e in .git build/ data/Scenarios alephone-ppc; do
	case " $flags " in *" --exclude=$e "*) ok "rsync excludes $e" ;; *) bad "rsync excludes $e" ;; esac
done
flags="$(source_stamp_rsync_excludes 2>/dev/null)"
case "$flags" in *nonexistent*) ok "rsync excludes fail closed with no list" ;; *) bad "rsync excludes fail closed" ;; esac

# The stamp ignores excluded paths and sees included ones.
mkdir -p "$TMP/src/build" "$TMP/src/Source_Files"
echo a > "$TMP/src/Source_Files/x.cpp"; echo o > "$TMP/src/build/junk.o"
s1="$(source_stamp_compute "$TMP/src" "$SOURCE_STAMP_EXCLUDES" 2>/dev/null)"
echo changed > "$TMP/src/build/junk.o"
s2="$(source_stamp_compute "$TMP/src" "$SOURCE_STAMP_EXCLUDES" 2>/dev/null)"
echo b > "$TMP/src/Source_Files/x.cpp"
s3="$(source_stamp_compute "$TMP/src" "$SOURCE_STAMP_EXCLUDES" 2>/dev/null)"
if [ -n "$s1" ] && [ "$s1" = "$s2" ] && [ "$s1" != "$s3" ]; then ok "source stamp tracks sources only"; else bad "source stamp tracks sources only ($s1 $s2 $s3)"; fi
else
	skipped=6
	echo "SKIP 6 source-stamp cells: needs an old-mac-build-host checkout (sibling dir or OLDMAC_BUILDHOST_REPO)"
fi

# shared.sh: pin and checkout errors, fetch, cache, bare-name rule. A throwaway
# checkout stands in for old-mac-build-host, so this needs no private repo.
SR="$TMP/shared-repo"; BH="$TMP/fake-buildhost"
mkdir -p "$SR/scripts" "$BH/scripts"
cp "$ROOT/scripts/shared.sh" "$SR/scripts/shared.sh"
printf '#!/bin/sh\necho "hello $*"\n' > "$BH/scripts/hello.sh"
git -C "$BH" init -q && git -C "$BH" add scripts/hello.sh &&
	git -C "$BH" -c user.name=t -c user.email=t@t commit -q -m x && git -C "$BH" tag shared-v1
shr() { OLDMAC_BUILDHOST_REPO="$BH" RETRO_SHARED_CACHE="$TMP/cache" "$SR/scripts/shared.sh" "$@"; }
if shr hello.sh >/dev/null 2>&1; then bad "shared.sh refuses without a pin file"; else ok "shared.sh refuses without a pin file"; fi
echo shared-v9 > "$SR/shared-scripts.pin"
if out="$(shr hello.sh 2>&1)"; then bad "shared.sh refuses an unknown pin"; else case "$out" in *"does not resolve"*) ok "shared.sh refuses an unknown pin" ;; *) bad "shared.sh unknown pin message: $out" ;; esac; fi
echo shared-v1 > "$SR/shared-scripts.pin"
eq "shared.sh runs the pinned script with args" "$(shr hello.sh a b)" "hello a b"
[ -n "$(ls "$TMP"/cache/*/hello.sh 2>/dev/null)" ] && ok "shared.sh caches the fetched script" || bad "shared.sh caches the fetched script"
if shr nope.sh >/dev/null 2>&1; then bad "shared.sh refuses a script absent at the pin"; else ok "shared.sh refuses a script absent at the pin"; fi
if shr ../hello.sh >/dev/null 2>&1; then bad "shared.sh refuses a path"; else ok "shared.sh refuses a path"; fi
if OLDMAC_BUILDHOST_REPO="$TMP/none" "$SR/scripts/shared.sh" hello.sh >/dev/null 2>&1; then bad "shared.sh refuses a missing checkout"; else ok "shared.sh refuses a missing checkout"; fi

# check-ppc-symbols.sh: argument handling, all before any ssh.
if out="$(ARCH=sparc "$ROOT/scripts/check-ppc-symbols.sh" 2>&1)"; then bad "check-ppc-symbols rejects a bad ARCH"; else case "$out" in *"ARCH must be"*) ok "check-ppc-symbols rejects a bad ARCH" ;; *) bad "check-ppc-symbols bad ARCH: $out" ;; esac; fi
if out="$("$ROOT/scripts/check-ppc-symbols.sh" "$TMP/missing" 2>&1)"; then bad "check-ppc-symbols rejects a missing binary"; else case "$out" in *"not found"*) ok "check-ppc-symbols rejects a missing binary" ;; *) bad "check-ppc-symbols missing binary: $out" ;; esac; fi
if out="$(env -u ALEPHONE_I386_BUILD_HOSTS ARCH=i386 "$ROOT/scripts/check-ppc-symbols.sh" 2>&1)"; then bad "check-ppc-symbols i386 needs a host"; else case "$out" in *ALEPHONE_I386_BUILD_HOSTS*) ok "check-ppc-symbols i386 needs a host" ;; *) bad "check-ppc-symbols i386 host: $out" ;; esac; fi

# i386 and x86_64 recipes refuse to guess a host (they stop before ssh).
for sc in build-deps-i386.sh build-sdl2-i386.sh build-deps-intel.sh; do
	if out="$(env -u BUILD_HOST -u ALEPHONE_I386_BUILD_HOSTS -u ALEPHONE_SDL_I386_BUILD_HOST "$ROOT/scripts/$sc" 2>&1)"; then bad "$sc needs a host"; else case "$out" in *ALEPHONE_*|*BUILD_HOST*) ok "$sc needs a host" ;; *) bad "$sc host message: $out" ;; esac; fi
done

# lib-fleet.sh: claim, release, release failure is reported. A fake shared.sh stands in for the picker.
LR="$TMP/lib-repo"; mkdir -p "$LR/scripts"
cp "$ROOT/scripts/lib-fleet.sh" "$LR/scripts/lib-fleet.sh"
cat > "$LR/scripts/shared.sh" <<'FAKE'
#!/bin/sh
case "$2" in
	--acquire) echo "fakehost${BUILD_HOSTS:+-$BUILD_HOSTS}" ;;
	--release) echo "$3" >> "$FAKE_RELEASED"; [ -z "${FAKE_RELEASE_FAIL:-}" ] ;;
esac
FAKE
chmod +x "$LR/scripts/shared.sh"
cat > "$TMP/lib-driver.sh" <<'DRV'
REPO_ROOT="$1"
. "$REPO_ROOT/scripts/lib-fleet.sh"
[ "${2:-}" = i386 ] && fleet_require_i386_hosts
fleet_acquire_build_host "test"
trap fleet_release_claim EXIT
echo "host=$BUILD_HOST"
DRV
: > "$TMP/released"
eq "lib-fleet claims a host" "$(FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR" | tail -1)" "host=fakehost"
eq "lib-fleet releases the claim on exit" "$(cat "$TMP/released")" "fakehost"
: > "$TMP/released"
eq "lib-fleet leaves a caller's claim alone" "$(BUILD_HOST=mine FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR")" "host=mine"
eq "lib-fleet does not release a caller's claim" "$(cat "$TMP/released")" ""
eq "lib-fleet i386 uses ALEPHONE_I386_BUILD_HOSTS" "$(ALEPHONE_I386_BUILD_HOSTS=hx FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR" i386 | tail -1)" "host=fakehost-hx"
if out="$(env -u ALEPHONE_I386_BUILD_HOSTS FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR" i386 2>&1)"; then bad "lib-fleet i386 refuses no host"; else ok "lib-fleet i386 refuses no host"; fi
out="$(FAKE_RELEASE_FAIL=1 FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR" 2>&1 >/dev/null)"
case "$out" in *"FAILED to release"*) ok "lib-fleet reports a failed release" ;; *) bad "lib-fleet reports a failed release: $out" ;; esac

# Public repo: no machine names or user paths in the tooling.
if grep -nE '/Users/[a-z]|mini-[a-z]|imac-[0-9a-z]' "$ROOT"/scripts/*.sh "$ROOT"/scripts/dmg-port.conf | grep -v 'scripts/shared.sh'; then bad "no machine names in scripts"; else ok "no machine names in scripts"; fi

[ "$fails" -eq 0 ] || { echo "$fails failed"; exit 1; }
if [ "$skipped" -gt 0 ]; then echo "passed, $skipped skipped (environment)"; else echo "all passed"; fi
