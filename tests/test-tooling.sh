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
# shellcheck disable=SC1091 # sourced from the repo under test
. "$ROOT/scripts/source-stamp.sh"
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

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
