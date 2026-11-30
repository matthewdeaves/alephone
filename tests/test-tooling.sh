#!/bin/bash
# tests/test-tooling.sh - fixture tests for the old-Mac build tooling; needs no Mac, no ssh.
# usage: tests/test-tooling.sh   (exit 0 = all pass)
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fails=0
skipped=0
ok()   { echo "ok   $1"; }
bad()  { echo "FAIL $1"; fails=$((fails + 1)); }
MACHO="$("$ROOT/scripts/shared.sh" --resolve macho-archs.sh 2>/dev/null)" || MACHO=
skip() { echo "SKIP $1"; skipped=$((skipped + 1)); }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: want '$3' got '$2'"; fi; }

# Mach-O fixtures: header bytes only (magic, cputype, cpusubtype).
printf '\xfe\xed\xfa\xce\0\0\0\x12\0\0\0\x09' > "$TMP/ppc750"
printf '\xcf\xfa\xed\xfe\x07\0\0\x01\x03\0\0\0' > "$TMP/x86_64"
# fat: magic, 2 archs, then {cputype, subtype, offset, size, align} each: ppc7400 (18/10), i386 (7/3)
printf '\xca\xfe\xba\xbe\0\0\0\x02\0\0\0\x12\0\0\0\x0a\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x07\0\0\0\x03\0\0\0\0\0\0\0\0\0\0\0\0' > "$TMP/fat"
printf 'not a macho file' > "$TMP/text"

if [ -n "$MACHO" ]; then
eq "macho-archs thin ppc750"  "$("$MACHO" "$TMP/ppc750")" "ppc750"
eq "macho-archs thin x86_64"  "$("$MACHO" "$TMP/x86_64")" "x86_64"
eq "macho-archs fat"          "$("$MACHO" "$TMP/fat")" "ppc7400 i386"
if "$MACHO" "$TMP/text" >/dev/null 2>&1; then bad "macho-archs rejects text"; else ok "macho-archs rejects text"; fi
if "$MACHO" "$TMP/missing" >/dev/null 2>&1; then bad "macho-archs rejects missing file"; else ok "macho-archs rejects missing file"; fi
else skip "macho-archs cells (pinned macho-archs.sh not resolvable; set OLDMAC_BUILDHOST_REPO)"; fi

# Argument parsing: build.sh stops at usage before touching any host.
if out="$("$ROOT/scripts/build.sh" 2>&1)"; then bad "build.sh no-arg fails"; else
	case "$out" in *usage*) ok "build.sh no-arg prints usage" ;; *) bad "build.sh no-arg prints usage: $out" ;; esac
fi

# Exclude lists: the hash list and the rsync flags come from one list.
# source-stamp.sh is a shared script fetched from the private build-host repo
# at the pinned shared-vN. Without that checkout (public CI) these cells are
# printed as SKIP with the reason; they are never counted as passes.
if stamp="$("$ROOT/scripts/shared.sh" --resolve source-stamp.sh 2>/dev/null)" && [ -f "$stamp" ]; then
# shellcheck source=/dev/null # fetched at the pinned shared-vN
. "$stamp"
# shellcheck disable=SC1091 # path is relative to $ROOT, which shellcheck cannot follow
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

# check-sdk-symbols.sh: argument handling, all before any ssh.
if out="$(ARCH=sparc "$ROOT/scripts/check-sdk-symbols.sh" 2>&1)"; then bad "check-sdk-symbols rejects a bad ARCH"; else case "$out" in *"ARCH must be"*) ok "check-sdk-symbols rejects a bad ARCH" ;; *) bad "check-sdk-symbols bad ARCH: $out" ;; esac; fi
if out="$("$ROOT/scripts/check-sdk-symbols.sh" "$TMP/missing" 2>&1)"; then bad "check-sdk-symbols rejects a missing binary"; else case "$out" in *"not found"*) ok "check-sdk-symbols rejects a missing binary" ;; *) bad "check-sdk-symbols missing binary: $out" ;; esac; fi

# lib-fleet.sh: claim, release, release failure is reported. A fake shared.sh stands in for the picker.
LR="$TMP/lib-repo"; mkdir -p "$LR/scripts"
cp "$ROOT/scripts/lib-fleet.sh" "$LR/scripts/lib-fleet.sh"
cat > "$LR/scripts/shared.sh" <<'FAKE'
#!/bin/sh
case "$1" in
	fleet-hosts.sh) printf '%s' "${FAKE_FLEET:-}" ;;
	*) case "$2" in
		--acquire) echo "fakehost${BUILD_HOSTS:+-$BUILD_HOSTS}" ;;
		--release) echo "$3" >> "$FAKE_RELEASED"; [ -z "${FAKE_RELEASE_FAIL:-}" ] ;;
	esac ;;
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
eq "lib-fleet i386 asks the fleet table" "$(FAKE_FLEET=$'ha\nhb\n' FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR" i386 | tail -1)" "host=fakehost-ha hb "
eq "lib-fleet i386 env overrides the table" "$(ALEPHONE_I386_BUILD_HOSTS=hx FAKE_FLEET=ha FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR" i386 | tail -1)" "host=fakehost-hx"
if out="$(env -u ALEPHONE_I386_BUILD_HOSTS FAKE_FLEET='' FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR" i386 2>&1)"; then bad "lib-fleet i386 refuses no host"; else case "$out" in *"no i386-cross host"*) ok "lib-fleet i386 refuses no host" ;; *) bad "lib-fleet i386 refuses no host: $out" ;; esac; fi

# Sandbox repo: the real scripts, a fake shared.sh (picker + fleet table) and a fake ssh/scp/rsync that
# record what they were asked and fail, so nothing reaches a host.
SB="$TMP/sb"; mkdir -p "$SB/scripts" "$SB/bin"
cp "$ROOT"/scripts/*.sh "$SB/scripts/"; cp "$LR/scripts/shared.sh" "$SB/scripts/shared.sh"
for t in ssh scp rsync; do printf '#!/bin/sh\necho "%s $*" >> "$FAKE_NET"\nexit 1\n' "$t" > "$SB/bin/$t"; chmod +x "$SB/bin/$t"; done
sbx() { env -u BUILD_HOST -u ALEPHONE_I386_BUILD_HOSTS -u ALEPHONE_SDL_I386_BUILD_HOST PATH="$SB/bin:$PATH" FAKE_NET="$TMP/net" FAKE_RELEASED="$TMP/released" "$@"; }
for sc in build-deps-i386.sh build-sdl2-i386.sh; do
	if out="$(FAKE_FLEET='' sbx "$SB/scripts/$sc" 2>&1)"; then bad "$sc needs an i386-cross host"; else case "$out" in *"no i386-cross host"*) ok "$sc needs an i386-cross host" ;; *) bad "$sc host message: $out" ;; esac; fi
done
if out="$(FAKE_FLEET='' ARCH=i386 sbx "$SB/scripts/check-sdk-symbols.sh" "$ROOT/tests/Info.plist" 2>&1)"; then bad "check-sdk-symbols i386 needs a host"; else case "$out" in *"no i386-cross host"*) ok "check-sdk-symbols i386 needs a host" ;; *) bad "check-sdk-symbols i386 host: $out" ;; esac; fi
# build-deps-intel claims its host and releases it, even when the first ssh step fails.
: > "$TMP/released"; : > "$TMP/net"
if sbx "$SB/scripts/build-deps-intel.sh" >/dev/null 2>&1; then bad "build-deps-intel fixture run fails at scp"; else ok "build-deps-intel fixture run fails at scp"; fi
eq "build-deps-intel claims and releases its host" "$(cat "$TMP/released")" "fakehost"
case "$(cat "$TMP/net")" in "scp "*fakehost:*) ok "build-deps-intel targets the claimed host" ;; *) bad "build-deps-intel targets the claimed host: $(cat "$TMP/net")" ;; esac

# package-dmg.sh: input validation stops it before any staging or Mac tool.
if out="$(ALEPHONE_MARATHON_DATA="$TMP/missing" "$ROOT/scripts/package-dmg.sh" 2>&1)"; then bad "package-dmg rejects a missing scenario"; else case "$out" in *"scenario directory missing"*) ok "package-dmg rejects a missing scenario" ;; *) bad "package-dmg missing scenario: $out" ;; esac; fi
mkdir -p "$TMP/sc/m1" "$TMP/sc/m2" "$TMP/sc/inf"; : > "$TMP/sc/m1/Map.scen"; : > "$TMP/sc/m2/Map.sceA"; : > "$TMP/sc/inf/Map.sceA"
if out="$(ALEPHONE_MARATHON_DATA="$TMP/sc/m1" ALEPHONE_MARATHON_2_DATA="$TMP/sc/m2" ALEPHONE_MARATHON_INFINITY_DATA="$TMP/sc/inf" ALEPHONE_BINARY="$TMP/nobin" "$ROOT/scripts/package-dmg.sh" 2>&1)"; then bad "package-dmg rejects a missing binary"; else case "$out" in *"no binary found"*) ok "package-dmg rejects a missing binary" ;; *) bad "package-dmg missing binary: $out" ;; esac; fi

# bench-adapter.sh: bench_launch on a fake ssh. A vm-role host defaults to classic GL; a log that cannot be read fails the round.
cp "$ROOT/scripts/bench-adapter.sh" "$SB/scripts/"
cat > "$SB/bin/ssh" <<'FSSH'
#!/bin/sh
for a; do cmd="$a"; done
echo "$cmd" >> "$FAKE_NET"
case "$cmd" in
	*"cat > "*) cat > "$FAKE_LAUNCH" ;;
	"cat '"*) if [ -n "${FAKE_LOGFAIL:-}" ]; then echo "no such file" >&2; exit 1; fi; echo "fps-log: 1 2 3" ;;
esac
exit 0
FSSH
cat > "$SB/scripts/shared.sh" <<'FSH'
#!/bin/sh
case "$1" in
	fleet-hosts.sh) echo vmhost ;;
	launch-game.sh) echo "PID 123" ;;
esac
FSH
chmod +x "$SB/bin/ssh" "$SB/scripts/shared.sh"
bl() { ( . "$SB/scripts/bench-adapter.sh"; mkdir -p "$TMP/wd"; : > "$TMP/net"; bench_launch "$1" 1 "$TMP/wd" ) ; }
out="$(sbx FAKE_LAUNCH="$TMP/launch" ALEPHONE_BENCH_SECS=0 bash -c "$(declare -f bl); SB='$SB'; TMP='$TMP'; bl vmhost" 2>&1)"
case "$out" in *EXIT=0*) ok "bench-adapter launches on a vm host" ;; *) bad "bench-adapter launch: $out" ;; esac
case "$(cat "$TMP/launch")" in *ALEPHONE_FORCE_CLASSIC_GL=1*) ok "bench-adapter defaults a vm host to classic GL" ;; *) bad "bench-adapter vm classic default" ;; esac
sbx FAKE_LAUNCH="$TMP/launch" ALEPHONE_BENCH_SECS=0 bash -c "$(declare -f bl); SB='$SB'; TMP='$TMP'; bl realhost" >/dev/null 2>&1
case "$(cat "$TMP/launch")" in *CLASSIC*) bad "bench-adapter leaves a real host on the shader renderer" ;; *) ok "bench-adapter leaves a real host on the shader renderer" ;; esac
out="$(sbx FAKE_LOGFAIL=1 FAKE_LAUNCH="$TMP/launch" ALEPHONE_BENCH_SECS=0 bash -c "$(declare -f bl); SB='$SB'; TMP='$TMP'; bl realhost" 2>&1)"
case "$out" in *EXIT=1*) ok "bench-adapter fails the round when the log is unreadable" ;; *) bad "bench-adapter unreadable log: $out" ;; esac
case "$(cat "$TMP/wd/log.txt")" in *"BENCH FAIL: could not read"*) ok "bench-adapter records the unreadable log" ;; *) bad "bench-adapter log note" ;; esac
# bench-fps.sh on the same fake ssh: classic GL is the default for a vm-role host only, ALEPHONE_BENCH_FORCE_CLASSIC=0 opts out.
cp "$ROOT/scripts/bench-fps.sh" "$SB/scripts/"
bf() { sbx RETRO_BENCH_LOCK="$1" FAKE_LAUNCH="$TMP/launch" "${@:2}" "$SB/scripts/bench-fps.sh" "$1" 1 0 >/dev/null 2>&1; }
bf vmhost && case "$(cat "$TMP/launch")" in *ALEPHONE_FORCE_CLASSIC_GL=1*) ok "bench-fps defaults a vm host to classic GL" ;; *) bad "bench-fps vm classic default" ;; esac
bf vmhost ALEPHONE_BENCH_FORCE_CLASSIC=0 && case "$(cat "$TMP/launch")" in *CLASSIC*) bad "bench-fps vm opt-out" ;; *) ok "bench-fps vm opt-out" ;; esac
bf realhost && case "$(cat "$TMP/launch")" in *CLASSIC*) bad "bench-fps leaves a real host on the shader renderer" ;; *) ok "bench-fps leaves a real host on the shader renderer" ;; esac

# package-dmg.sh: a signing failure fails the package and leaves no slices dir behind.
ln -s "$ROOT/Xcode" "$SB/Xcode"; cp "$ROOT/scripts/package-dmg.sh" "$SB/scripts/"
mkdir -p "$TMP/tmpd"; printf '#!/bin/sh\nexit 0\n' > "$SB/bin/otool"; chmod +x "$SB/bin/otool"
if [ -n "$MACHO" ]; then
# the sandbox shared.sh is a fake, so the sandbox gets the pinned canonical macho-archs.sh itself
cp "$MACHO" "$SB/scripts/macho-archs.sh"; chmod +x "$SB/scripts/macho-archs.sh"
pd() { env ALEPHONE_MARATHON_DATA="$TMP/sc/m1" ALEPHONE_MARATHON_2_DATA="$TMP/sc/m2" ALEPHONE_MARATHON_INFINITY_DATA="$TMP/sc/inf" ALEPHONE_BINARY="${PD_BIN:-$TMP/ppc750}" TMPDIR="$TMP/tmpd" PATH="$SB/bin:$PATH" "$SB/scripts/package-dmg.sh" 2>&1; }
if out="$(pd)"; then bad "package-dmg fails without llvm-lipo"; else case "$out" in *"llvm-lipo not found"*) ok "package-dmg fails without llvm-lipo" ;; *) bad "package-dmg no llvm-lipo: $out" ;; esac; fi
printf '#!/bin/sh\nexit 0\n' > "$SB/bin/llvm-lipo"; printf '#!/bin/sh\necho boom >&2\nexit 1\n' > "$SB/bin/codesign"; chmod +x "$SB/bin/llvm-lipo" "$SB/bin/codesign"
printf '\xca\xfe\xba\xbe\0\0\0\x02\0\0\0\x12\0\0\0\x0a\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\x07\0\0\0\x03\0\0\0\0\0\0\0\0\0\0\0\0' > "$TMP/fatppc"
if out="$(PD_BIN="$TMP/fatppc" pd)"; then bad "package-dmg fails when codesign fails"; else case "$out" in *"signing the i386 slice failed"*) ok "package-dmg fails when codesign fails" ;; *) bad "package-dmg codesign failure: $out" ;; esac; fi
eq "package-dmg removes its slices dir on failure" "$(ls "$TMP/tmpd")" ""
else skip "package-dmg cells (pinned macho-archs.sh not resolvable; set OLDMAC_BUILDHOST_REPO)"; fi

out="$(FAKE_RELEASE_FAIL=1 FAKE_RELEASED="$TMP/released" bash "$TMP/lib-driver.sh" "$LR" 2>&1 >/dev/null)"
case "$out" in *"FAILED to release"*) ok "lib-fleet reports a failed release" ;; *) bad "lib-fleet reports a failed release: $out" ;; esac

# arm64 lease route: usage, refusal off Apple Silicon, one well-formed pin per tarball.
out="$("$ROOT/scripts/arm64-lease.sh" 2>&1)" && bad "arm64-lease.sh no-arg fails" || case "$out" in *"arm64-lease.sh bundle"*) ok "arm64-lease.sh no-arg prints usage" ;; *) bad "arm64-lease.sh usage: $out" ;; esac
if [ "$(uname -m)" != arm64 ]; then
	out="$(ALEPHONE_ARM64_VENDOR="$TMP" ALEPHONE_ARM64_PREFIX="$TMP/p" "$ROOT/scripts/build-deps-arm64.sh" 2>&1)" && bad "build-deps-arm64.sh refuses off arm64" || case "$out" in *"Apple Silicon"*) ok "build-deps-arm64.sh refuses off arm64" ;; *) bad "build-deps-arm64.sh refusal: $out" ;; esac
fi
# shellcheck disable=SC1091
bad_pins=$(. "$ROOT/scripts/arm64-pins.sh"; for e in "${ARM64_PINS[@]}" "$SNDFILE_XZ"; do IFS='|' read -r n h u <<<"$e"; [ -n "$n" ] && [ "${#h}" = 64 ] && case "$u" in https://*) ;; *) echo "$n";; esac || echo "$n"; done)
[ -z "$bad_pins" ] && ok "arm64 pins are name|sha256|https url" || bad "arm64 pins malformed: $bad_pins"

# Public repo: no machine names or user paths in the tooling.
if grep -nE '/Users/[a-z]|mini-[a-z]|imac-[0-9a-z]' "$ROOT"/scripts/*.sh "$ROOT"/scripts/dmg-port.conf | grep -v 'scripts/shared.sh'; then bad "no machine names in scripts"; else ok "no machine names in scripts"; fi

# Deferred quit on TERM/INT/HUP (Source_Files/shell.cpp): the handler only sets a flag and
# chains to the previous (SDL's) handler; repeats are harmless; the main loop reads the flag.
SH="$ROOT/Source_Files/shell.cpp"
CXX=$(command -v c++ || command -v g++ || command -v clang++ || true)
if [ -z "$CXX" ]; then skip "deferred-quit harness (no host C++ compiler)"
else
	sed -n '/^#if !defined(__WIN32__)$/,/^#else$/p' "$SH" | sed '1d;$d' > "$TMP/quitsig.inc"
	cat > "$TMP/quitsig.cpp" <<'CPP'
#include <stdio.h>
#include "quitsig.inc"
static volatile sig_atomic_t prev_calls = 0;
static void prev_handler(int) { prev_calls = prev_calls + 1; signal(SIGTERM, prev_handler); }
int main() {
	signal(SIGTERM, prev_handler); signal(SIGINT, prev_handler);   /* SDL's two; HUP stays default */
	install_quit_signal_handlers();
	if (quit_signal_received()) return 1;
	raise(SIGHUP); if (!quit_signal_received() || prev_calls != 0) return 2;
	quit_signal_pending = 0; raise(SIGTERM); if (!quit_signal_received() || prev_calls != 1) return 3;
	raise(SIGTERM); raise(SIGINT); if (prev_calls != 3) return 4;   /* ours still armed after SDL re-arms */
	return 0;
}
CPP
	if "$CXX" -Wall -Werror -o "$TMP/quitsig" -I"$TMP" "$TMP/quitsig.cpp" 2>"$TMP/quitsig.err" && "$TMP/quitsig"; then
		ok "TERM/INT/HUP set the deferred-quit flag, chain to the previous handler, stay armed"
	else bad "deferred-quit harness rc=$? $(head -3 "$TMP/quitsig.err")"; fi
fi
body=$(sed -n '/^static void quit_signal_handler/,/^}/p' "$SH")
if grep -qE 'exit *\(|SDL_|printf|malloc|set_game_state|shutdown' <<<"$body"; then bad "quit signal handler does teardown"
else ok "quit signal handler is flag-and-chain only"; fi
grep -q 'install_quit_signal_handlers();' "$SH" && grep -q 'if (quit_signal_received())' "$SH" \
	&& ok "handlers installed and polled by the main loop" || bad "deferred-quit wiring missing"


# Public repo: no fleet host name or LAN address anywhere in the tracked tree
# (paths or contents). Machines are named by hardware role (g4-mini-tiger,
# g5-imac, ...); the real alias lives in old-mac-build-host's private fleet
# tables. The old names are already public in history, so listing them leaks
# nothing new. Needs GNU grep -P.
fleet_re='(?<![A-Za-z])(mini-g4|g4-mini(?!-tiger)|imac-g5|quicksilver|(?<!g4-)sawtooth|yosemite(-tiger)?|mini-sl|mini-intel2?|(?<!intel-)imac-2019|g5-(desktop|panther|tiger)|(?<!g5-)quad-(tiger|leopard)|qemu-tiger3d|lion-build[12]|snow-build1|sequoia-build|macs-Computer|Hayleys-[A-Za-z-]*Air)(?![A-Za-z])|\b(10\.188|192\.168)\.[0-9]+\.[0-9]+\b|[A-Za-z0-9-]+\.lan\b'
if ! grep -qP "$fleet_re" <<<$'ssh mini-g4\n192.168.1.5\nbox.lan' \
   || grep -qP "$fleet_re" <<<'g4-mini-tiger g4-sawtooth-tower g3-bw-panther g5-tower-tiger intel-imac-2019 g5-quad-tiger Yosemite'; then
	FLEET_SELF_BAD=1
fi
FLEET_EXCL='^tests/test-tooling\.sh$'
fleet_hits=$( { git ls-files | grep -P "$fleet_re"
	git ls-files -z | grep -zvE "$FLEET_EXCL" | xargs -0 grep -IlP "$fleet_re" 2>/dev/null; } | sort -u | head -20 ) || true
if [ -n "${FLEET_SELF_BAD:-}" ]; then bad "fleet-name detector self-test failed"
elif [ -n "$fleet_hits" ]; then bad "fleet host names or LAN addresses in the tracked tree: $(echo $fleet_hits)"
else ok "no fleet host name or LAN address in the tracked tree"; fi

[ "$fails" -eq 0 ] || { echo "$fails failed"; exit 1; }
if [ "$skipped" -gt 0 ]; then echo "passed, $skipped skipped (environment)"; else echo "all passed"; fi
