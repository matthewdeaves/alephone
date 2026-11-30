#!/usr/bin/env bash
# package-dmg.sh - Package Marathon 1, 2, Infinity into one Aleph One.app
# (built-in scenario chooser picks between them) and a DMG
# usage: scripts/package-dmg.sh
# output: dist/Marathon-OldMac.dmg
# env:    ALEPHONE_DMG_HOST=<Tiger PowerPC Mac>  run hdiutil there (a Linux box has none): the staged
#           image is rsynced over, packaged, checked byte for byte against the stage, fetched back
#         ALEPHONE_UNSIGNED=1  skip ad-hoc signing when there is no codesign (candidate DMGs that
#           carry no arm64 slice; Intel and PowerPC code runs unsigned)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# sha256 of the slice with Mach-O cputype $2 in fat file $1 (18 = PowerPC);
# empty if the file is thin or has no such slice (#40).
slice_digest () {
	python3 - "$1" "$2" <<'PY'
import hashlib, struct, sys
d = open(sys.argv[1], 'rb').read()
if d[:4] == b'\xca\xfe\xba\xbe':
    for i in range(struct.unpack('>I', d[4:8])[0]):
        ct, cs, off, size, al = struct.unpack('>iiIII', d[8 + 20 * i:28 + 20 * i])
        if ct == int(sys.argv[2]):
            print(hashlib.sha256(d[off:off + size]).hexdigest())
            break
PY
}
cd "$REPO_ROOT"

# --match keeps a server-vX.Y.Z tag out of the client DMG name (BUGFIXES.md, alephone#9).
VERSION="$(git describe --tags --always --dirty --match 'release-*' --match 'v[0-9]*' 2>/dev/null || echo "1.11")"
DIST_DIR="$REPO_ROOT/dist"
STAGE_DIR="$REPO_ROOT/dist/staging-dmg"
DMG_NAME="Marathon-OldMac-${VERSION}.dmg"

# Scenario data comes from the checked-out submodules; the env vars override.
MARATHON_DATA="${ALEPHONE_MARATHON_DATA:-$REPO_ROOT/data/Scenarios/Marathon}"
MARATHON_2_DATA="${ALEPHONE_MARATHON_2_DATA:-$REPO_ROOT/data/Scenarios/Marathon 2}"
MARATHON_INFINITY_DATA="${ALEPHONE_MARATHON_INFINITY_DATA:-$REPO_ROOT/data/Scenarios/Marathon Infinity}"

for scenario in "$MARATHON_DATA" "$MARATHON_2_DATA" "$MARATHON_INFINITY_DATA"; do
	[ -d "$scenario" ] || { echo "package-dmg.sh: scenario directory missing: $scenario" >&2; exit 1; }
done

[ -f "$MARATHON_DATA/Map.scen" ] || { echo "package-dmg.sh: Marathon Map.scen missing from $MARATHON_DATA" >&2; exit 1; }
[ -f "$MARATHON_2_DATA/Map.sceA" ] || { echo "package-dmg.sh: Marathon 2 Map.sceA missing from $MARATHON_2_DATA" >&2; exit 1; }
[ -f "$MARATHON_INFINITY_DATA/Map.sceA" ] || { echo "package-dmg.sh: Marathon Infinity Map.sceA missing from $MARATHON_INFINITY_DATA" >&2; exit 1; }

# Ensure binary exists.  A caller staging one architecture for validation may
# select it explicitly; otherwise retain the historic fat-then-PPC fallback.
# Checked before any destructive staging step below -- see the comment there.
BIN_SRC="${ALEPHONE_BINARY:-$REPO_ROOT/build/alephone}"
if [ ! -f "$BIN_SRC" ] && [ -z "${ALEPHONE_BINARY:-}" ]; then
	BIN_SRC="$REPO_ROOT/build/alephone-ppc"
fi
[ -f "$BIN_SRC" ] || { echo "package-dmg.sh: no binary found in build/"; exit 1; }

# Do not destroy a previous staging tree until every required input -- scenario
# data above, binary above -- has passed validation.  A bad override must
# leave the last inspectable candidate intact for diagnosis or rollback.
mkdir -p "$DIST_DIR" "$STAGE_DIR"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/Aleph One/Scenarios"
SLICES_DIR="$(mktemp -d "${TMPDIR:-/tmp}/slices.XXXXXX")"
trap 'rm -rf "$SLICES_DIR"' EXIT
# #40: not lipo -- the workstation's lipo no longer lists ppc slices.
BIN_ARCHS="$("$REPO_ROOT/scripts/macho-archs.sh" "$BIN_SRC")"
case "$BIN_ARCHS" in
	*ppc*) BIN_HAS_PPC=1 ;;
	*) BIN_HAS_PPC=0 ;;
esac
if otool -L "$BIN_SRC" | grep -q 'libSDL2-2.0.0.dylib'; then
	BIN_NEEDS_SDL2=1
else
	BIN_NEEDS_SDL2=0
fi

echo "================================================================"
echo "Packaging Marathon Games for Mac OS X (Panther/Tiger/Leopard/Lion)"
echo "  Engine Binary: $BIN_SRC"
echo "  Version:       $VERSION"
echo "================================================================"

bundle_plist() {
	local GAME_NAME="$1" APP_DIR="$2" PLIST_SRC="$3"
	if [ -f "$PLIST_SRC" ]; then
		# Patch LSMinimumSystemVersion for Panther/Tiger; replace Xcode placeholders that break Gatekeeper
		sed -e '/<key>LSMinimumSystemVersion<\/key>/{n;s/<string>.*<\/string>/<string>10.3.9<\/string>/;}' \
			-e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/org.bungie.alephone.${GAME_NAME// /}/g" \
			-e "s/A1_DISPLAY_VERSION/${VERSION}/g" \
			-e "s/A1_DATE_VERSION/${VERSION}/g" \
			"$PLIST_SRC" > "$APP_DIR/Contents/Info.plist"
	else
		cat > "$APP_DIR/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>${GAME_NAME}</string>
	<key>CFBundleIconFile</key>
	<string>${GAME_NAME}.icns</string>
	<key>CFBundleIdentifier</key>
	<string>org.bungie.alephone.${GAME_NAME// /}</string>
	<key>CFBundleName</key>
	<string>${GAME_NAME}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${VERSION}</string>
	<key>LSMinimumSystemVersion</key>
	<string>10.3.9</string>
</dict>
</plist>
EOF
	fi
}

bundle_resources() {
	local APP_DIR="$1" ICON_SRC="$2"
	# Icon under its own filename: it must match CFBundleIconFile (BUGFIXES.md, alephone#13).
	if [ -f "$ICON_SRC" ]; then
		cp "$ICON_SRC" "$APP_DIR/Contents/Resources/$(basename "$ICON_SRC")"
	fi

	# Document icons
	cp "$REPO_ROOT/Xcode/App_Resources/DataFileIcons/"*.icns "$APP_DIR/Contents/Resources/"

	# Bundle SDL2, the one dynamic dependency, so the app is self-contained (BUGFIXES.md, alephone#5).
	# Prefer the fused universal dylib from build.sh over the x86_64-only copy.
	SDL2_DYLIB="$REPO_ROOT/build/deps-fat/libSDL2-2.0.0.dylib"
	[ -f "$SDL2_DYLIB" ] || SDL2_DYLIB="$REPO_ROOT/build/deps-x86_64/libSDL2-2.0.0.dylib"
	if [ "$BIN_NEEDS_SDL2" = 0 ]; then
		echo "[package] $BIN_SRC has no SDL2 dylib dependency; no Frameworks copy needed"
	elif [ -f "$SDL2_DYLIB" ]; then
		mkdir -p "$APP_DIR/Contents/Frameworks"
		cp "$SDL2_DYLIB" "$APP_DIR/Contents/Frameworks/libSDL2-2.0.0.dylib"
		chmod +w "$APP_DIR/Contents/Frameworks/libSDL2-2.0.0.dylib"
		install_name_tool -id "@executable_path/../Frameworks/libSDL2-2.0.0.dylib" \
			"$APP_DIR/Contents/Frameworks/libSDL2-2.0.0.dylib"
		# The @executable_path retarget happens on each thin slice in build.sh and
		# build-arm64.sh; install_name_tool must never touch the ppc app binary.
	else
		echo "WARNING: $SDL2_DYLIB not found -- x86_64/arm64 slices will crash at" >&2
		echo "  launch off this build host. Run scripts/build.sh x86_64 and/or" >&2
		echo "  scripts/build-arm64.sh first." >&2
	fi
}

# Sign every non-ppc slice of the fat executable and -replace it in place; the
# ppc slice is never rewritten and must stay byte-identical (alephone#34, #40).
# Returns 1 when signing fails; the caller aborts the package.
sign_non_ppc_slices() {
	local EXEC_PATH="$1" LOG="$2"
	local LLIPO SLICE PPC_BEFORE PPC_AFTER REPLACE_ARGS=""
	LLIPO="$(command -v llvm-lipo || true)"
	[ -n "$LLIPO" ] || [ ! -x /opt/homebrew/opt/llvm/bin/llvm-lipo ] || LLIPO=/opt/homebrew/opt/llvm/bin/llvm-lipo
	if [ -z "$LLIPO" ]; then
		echo "package-dmg.sh: llvm-lipo not found; cannot sign the non-ppc slices of $EXEC_PATH" >&2
		return 1
	fi
	PPC_BEFORE="$(slice_digest "$EXEC_PATH" 18)"
	for SLICE in $("$REPO_ROOT/scripts/macho-archs.sh" "$EXEC_PATH"); do
		case "$SLICE" in ppc*) continue ;; esac
		if "$LLIPO" "$EXEC_PATH" -thin "$SLICE" -output "$SLICES_DIR/$SLICE" 2>>"$LOG" \
			&& codesign --force --sign - "$SLICES_DIR/$SLICE" 2>>"$LOG"; then
			REPLACE_ARGS="$REPLACE_ARGS -replace $SLICE $SLICES_DIR/$SLICE"
		else
			echo "package-dmg.sh: signing the $SLICE slice failed, see $LOG" >&2
			cat "$LOG" >&2
			return 1
		fi
	done
	# shellcheck disable=SC2086 # REPLACE_ARGS is a word list built above
	if ! "$LLIPO" "$EXEC_PATH" $REPLACE_ARGS -output "$SLICES_DIR/fat" 2>>"$LOG"; then
		echo "package-dmg.sh: llvm-lipo -replace failed, see $LOG" >&2
		cat "$LOG" >&2
		return 1
	fi
	PPC_AFTER="$(slice_digest "$SLICES_DIR/fat" 18)"
	if [ -z "$PPC_BEFORE" ] || [ "$PPC_BEFORE" != "$PPC_AFTER" ]; then
		echo "package-dmg.sh: ppc slice changed during signing ($PPC_BEFORE -> $PPC_AFTER); refusing to package it" >&2
		return 1
	fi
	mv "$SLICES_DIR/fat" "$EXEC_PATH" && chmod 755 "$EXEC_PATH"
	echo "[package] PPC slice present; signed the non-ppc slices only, ppc bytes untouched ($PPC_AFTER)"
}

# A signing failure fails the package: no DMG ships unsigned (alephone#34).
sign_bundle() {
	local GAME_NAME="$1" APP_DIR="$2" EXEC_NAME="$3"
	local LOG="/tmp/codesign-${GAME_NAME// /_}.log"
	: > "$LOG"
	# codesign rejects a quarantined tree. Shared primitive, pinned via shared.sh.
	"$REPO_ROOT/scripts/shared.sh" clear-launch-quarantine.sh "$APP_DIR"
	if [ "${ALEPHONE_UNSIGNED:-0}" = 1 ]; then
		case " $BIN_ARCHS " in *" arm64 "*) echo "package-dmg.sh: ALEPHONE_UNSIGNED=1 with an arm64 slice would not launch on Apple Silicon" >&2; exit 1 ;; esac
		echo "[package] WARNING: ALEPHONE_UNSIGNED=1, shipping unsigned (no arm64 slice, so it still runs)" >&2
	elif [ "$BIN_HAS_PPC" = 1 ]; then
		# Signing the whole bundle would add LC_CODE_SIGNATURE to the ppc candidate.
		sign_non_ppc_slices "$APP_DIR/Contents/MacOS/$EXEC_NAME" "$LOG" || exit 1
	elif codesign --force --deep -s - "$APP_DIR" 2>"$LOG"; then
		codesign --verify --verbose=2 "$APP_DIR" 2>&1 | sed 's/^/  [codesign] /'
	else
		echo "package-dmg.sh: ad-hoc codesign failed for $APP_DIR, see $LOG" >&2
		cat "$LOG" >&2
		exit 1
	fi
}

md5_local() { { md5sum "$1" 2>/dev/null || md5 -r "$1"; } | cut -d" " -f1; }

# make_dmg_remote HOST: package $STAGE_DIR on a Tiger PowerPC Mac and fetch the image. The app's
# Finder bundle bit is set there (rsync -a drops it), then the mounted image's binary is hashed
# against the stage and the fetched file against the remote one; three tries.
make_dmg_remote() {
	local host="$1" ssh_opts="-o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15"
	local remote="/tmp/alephone-dmg-$$" want got rsync_extra="" attempt remote_md5 local_md5
	local rel="Aleph One/Aleph One.app/Contents/MacOS/Aleph One"
	# shellcheck disable=SC2086 # ssh_opts is a word list
	case "$(ssh $ssh_opts "$host" 'rsync --version 2>/dev/null | head -1')" in
		*"version 2."*) rsync_extra="--protocol=29" ;;
	esac
	want="$(md5_local "$STAGE_DIR/$rel")"
	for attempt in 1 2 3; do
		echo "[package] attempt $attempt/3: packaging on $host"
		# shellcheck disable=SC2086
		ssh $ssh_opts "$host" "rm -rf '$remote' && mkdir -p '$remote'" &&
		rsync -a $rsync_extra -e "ssh $ssh_opts" "$STAGE_DIR/" "$host:$remote/img/" &&
		ssh $ssh_opts "$host" "/Developer/Tools/SetFile -a B '$remote/img/Aleph One/Aleph One.app'; \
			hdiutil create -volname 'Marathon Games' -srcfolder '$remote/img' -ov -format UDZO -fs HFS+ -layout SPUD '$remote/out.dmg' && \
			hdiutil verify '$remote/out.dmg' >/dev/null" || continue
		# attach without -mountpoint (Tiger lacks it); read device and mount point from the output
		# shellcheck disable=SC2086
		got="$(ssh $ssh_opts "$host" bash -s "$remote" <<'REMOTE_EOF'
OUT=$(hdiutil attach -nobrowse -readonly "$1/out.dmg" 2>/dev/null) || exit 7
DEV=$(echo "$OUT" | awk 'NR==1 {print $1}')
MP=$(echo "$OUT" | sed -n 's|^.*[[:space:]]\(/Volumes/.*\)$|\1|p' | tail -n 1)
[ -n "$DEV" ] && [ -n "$MP" ] || exit 7
md5 "$MP/Aleph One/Aleph One.app/Contents/MacOS/Aleph One" 2>/dev/null | awk '{print $NF}'
hdiutil detach "$DEV" >/dev/null 2>&1 || hdiutil detach -force "$DEV" >/dev/null 2>&1 || true
REMOTE_EOF
		)" || got=""
		[ "$got" = "$want" ] || { echo "[package] image holds '$got', stage has '$want'; retrying" >&2; continue; }
		# shellcheck disable=SC2086
		scp $ssh_opts -q "$host:$remote/out.dmg" "$DMG_PATH" || continue
		# shellcheck disable=SC2086
		remote_md5="$(ssh $ssh_opts "$host" "md5 '$remote/out.dmg' | awk '{print \$NF}'")"
		local_md5="$(md5_local "$DMG_PATH")"
		# shellcheck disable=SC2086
		ssh $ssh_opts "$host" "rm -rf '$remote'" 2>/dev/null || true
		[ "$remote_md5" = "$local_md5" ] && { echo "[package] verified: the binary inside the image matches the stage"; return 0; }
		echo "[package] fetched image differs from the remote one; retrying" >&2
	done
	echo "package-dmg.sh: no clean image from $host after 3 tries" >&2
	exit 1
}

create_app_bundle() {
	local GAME_NAME="$1"
	local APP_DIR="$2"
	local ICON_SRC="$3"
	local PLIST_SRC="$4"

	mkdir -p "$APP_DIR/Contents/MacOS"
	mkdir -p "$APP_DIR/Contents/Resources"

	# Info.plist parsing for executable name
	local EXEC_NAME="$GAME_NAME"
	if [ -f "$PLIST_SRC" ]; then
		# Extract CFBundleExecutable using sed
		EXEC_NAME=$(sed -n '/<key>CFBundleExecutable<\/key>/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' "$PLIST_SRC")
	fi

	# Binary
	cp "$BIN_SRC" "$APP_DIR/Contents/MacOS/$EXEC_NAME"
	chmod +x "$APP_DIR/Contents/MacOS/$EXEC_NAME"

	# PkgInfo
	echo -n "APPL????" > "$APP_DIR/Contents/PkgInfo"

	bundle_plist "$GAME_NAME" "$APP_DIR" "$PLIST_SRC"
	bundle_resources "$APP_DIR" "$ICON_SRC"
	sign_bundle "$GAME_NAME" "$APP_DIR" "$EXEC_NAME"
}

# One app: the engine's built-in ScenarioChooser picks between the primary scenario
# beside the .app and the ones under Scenarios/ (alephone#13).
echo "[1/2] Creating Aleph One.app (Marathon 1 as primary scenario, 2/Infinity via the built-in chooser)..."
create_app_bundle "Aleph One" \
	"$STAGE_DIR/Aleph One/Aleph One.app" \
	"$REPO_ROOT/Xcode/App_Resources/AlephOne/AlephOne.icns" \
	"$REPO_ROOT/Xcode/App_Resources/AlephOne/Info.plist"
# Primary scenario: siblings of the .app itself (matches add_primary_scenario
# using kPathDefaultData, which resolves to the app's own containing folder).
rsync -a --exclude='.git' "$MARATHON_DATA/" "$STAGE_DIR/Aleph One/"
# Everything else: one subdirectory per scenario under Scenarios/.
rsync -a --exclude='.git' "$MARATHON_2_DATA/" "$STAGE_DIR/Aleph One/Scenarios/Marathon 2/"
rsync -a --exclude='.git' "$MARATHON_INFINITY_DATA/" "$STAGE_DIR/Aleph One/Scenarios/Marathon Infinity/"

# Add README
cat > "$STAGE_DIR/README.txt" << 'EOF'
Aleph One — Marathon 1, 2, & Infinity for Mac OS X
Universal Fat Binary spanning PowerPC (10.3.9 Panther / 10.4 Tiger / 10.5 Leopard) and Intel (10.4 through 10.7+).

Running the games:
  - Drag the "Aleph One" folder to your Desktop or Applications folder.
  - Double-click Aleph One.app. A scenario picker shows Marathon, Marathon 2,
    and Marathon Infinity -- pick one to play. Each remembers its own saved
    games and preferences separately.

If Aleph One.app shows an error about 'Map', 'Shapes', 'Images' and
'Sounds', or does nothing at all when double-clicked:
  - Open the "Aleph One" folder and double-click "Fix Launch Problems.command"
    once. It opens a Terminal window, fixes the download flag macOS puts on
    software from the internet, and closes when done. Then try
    Aleph One.app again.
  - This only needs running once per copy of the game.
  - Only needed on OS X 10.7 (Lion) or later -- older Macs (Panther, Tiger,
    Leopard, Snow Leopard) don't have this download-flag feature at all, so
    Aleph One.app should just launch directly there.
EOF

# The DMG itself is quarantined by Safari, so the strip below cannot help a real
# download; ship a self-contained double-click fix inside the "Aleph One" folder
# (BUGFIXES.md, alephone#5).
cat > "$STAGE_DIR/Aleph One/Fix Launch Problems.command" << 'FIXEOF'
#!/bin/sh
# Fix Launch Problems.command - clears the macOS "downloaded from the
# internet" flag that can make Aleph One.app launch cut off from its own
# data files (see the README's "If Aleph One.app shows an error" section).
# Safe to run more than once; does nothing if there is nothing to fix.
# Self-contained on purpose: it must survive a single-folder drag (package-dmg.sh).
#
# Gatekeeper and download quarantine do not exist before 10.7, so on older Macs say so and stop.
set -eu
cd "$(dirname "$0")"

OS_VERSION="$(sw_vers -productVersion 2>/dev/null || echo 0.0)"
OS_MAJOR="$(echo "$OS_VERSION" | cut -d. -f1)"
OS_MINOR="$(echo "$OS_VERSION" | cut -d. -f2)"
case "$OS_MAJOR" in ''|*[!0-9]*) OS_MAJOR=0 ;; esac
case "$OS_MINOR" in ''|*[!0-9]*) OS_MINOR=0 ;; esac
HAS_GATEKEEPER=0
if [ "$OS_MAJOR" -gt 10 ]; then
	HAS_GATEKEEPER=1
elif [ "$OS_MAJOR" -eq 10 ] && [ "$OS_MINOR" -ge 7 ]; then
	HAS_GATEKEEPER=1
fi
if [ "$HAS_GATEKEEPER" = 0 ]; then
	echo "This Mac is running macOS $OS_VERSION."
	echo "Gatekeeper and the download-flag feature this tool clears were"
	echo "introduced in OS X 10.7 (Lion) -- this Mac doesn't have them, so"
	echo "there's nothing here for this tool to fix."
	echo
	echo "Just double-click Aleph One.app directly."
	echo
	printf 'Press Return to close this window...'
	read -r _
	exit 0
fi

echo "Fixing Aleph One's launch flags..."
echo
if [ ! -e "Aleph One.app" ]; then
	echo "Couldn't find Aleph One.app next to this script."
	echo "Keep this file inside the 'Aleph One' folder and try again."
	echo
	printf 'Press Return to close this window...'
	read -r _
	exit 1
fi

TARGET="."

# Presence check trusted only via -l's printed output (see
# clear-launch-quarantine.sh): xattr's own exit codes lie about presence on
# more than one xattr build encountered on this fleet.
has_quarantine() { xattr -l "$1" 2>/dev/null | grep -q '^com\.apple\.quarantine:'; }

had_flag=0
find "$TARGET" 2>/dev/null | while IFS= read -r f; do
	has_quarantine "$f" && echo found
done | grep -q found && had_flag=1

# Fast recursive form first (modern xattr); fall back to a manual walk with
# non-recursive -d per file for older xattr builds (no -r flag at all on
# some OS versions still in the fleet) that would otherwise just print
# usage and do nothing.
# Per-file xattr -d exits non-zero when the flag is absent, so success is
# judged by re-scanning, not by exit codes.
xattr -dr com.apple.quarantine "$TARGET" >/dev/null 2>&1 || :
find "$TARGET" 2>/dev/null | while IFS= read -r f; do
	xattr -d com.apple.quarantine "$f" >/dev/null 2>&1 || :
done
if find "$TARGET" 2>/dev/null | while IFS= read -r f; do
	has_quarantine "$f" && echo left
done | grep -q left; then
	echo "package-dmg.sh: could not clear the download flag on $TARGET" >&2
	exit 1
fi

if [ "$had_flag" = 1 ]; then
	echo "Cleared the download flag."
else
	echo "Nothing to fix -- no download flag was set."
fi

# Force LaunchServices to re-register the app: a stale registration can
# make Finder open the wrong copy, independent of the quarantine flag.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
if [ -x "$LSREGISTER" ]; then
	find "$TARGET" -maxdepth 4 -iname "*.app" -print 2>/dev/null | while IFS= read -r a; do
		[ -n "$a" ] || continue
		"$LSREGISTER" -f "$a" >/dev/null 2>&1 || true
	done
fi

echo
echo "Done. Close this window, then double-click Aleph One.app again."
echo
printf 'Press Return to close this window...'
read -r _
FIXEOF
chmod +x "$STAGE_DIR/Aleph One/Fix Launch Problems.command"

# Defense in depth: strip quarantine from the whole staged tree (scenario
# data was rsync'd from /tmp, which may itself have picked up the attribute).
"$REPO_ROOT/scripts/shared.sh" clear-launch-quarantine.sh "$STAGE_DIR"

echo "[2/2] Creating DMG disk image..."
DMG_PATH="$DIST_DIR/$DMG_NAME"
rm -f "$DMG_PATH"
# -layout SPUD: Panther cannot mount hdiutil's default GPT image (BUGFIXES.md).
if [ -n "${ALEPHONE_DMG_HOST:-}" ]; then
	make_dmg_remote "$ALEPHONE_DMG_HOST"
else
	hdiutil create -volname "Marathon Games" \
		-srcfolder "$STAGE_DIR" \
		-ov -format UDZO \
		-fs HFS+ \
		-layout SPUD \
		"$DMG_PATH"
fi

echo "================================================================"
echo "DMG successfully created:"
echo "  $DMG_PATH"
echo "  Size: $(ls -lh "$DMG_PATH" | awk '{print $5}')"
echo "================================================================"
