#!/usr/bin/env bash
# package-dmg.sh - Package Marathon 1, 2, Infinity into one Aleph One.app
# (built-in scenario chooser picks between them) and a DMG
# usage: scripts/package-dmg.sh
# output: dist/Marathon-OldMac.dmg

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

# --match restricts to client-tag patterns (release-* / vX.Y.Z) so this never
# picks up a server-vX.Y.Z tag pointing at the same commit -- that collision
# is real: server-v1.0.0 (alephone#9) and this script's HEAD landed on the
# same commit, and a bare `git describe` named a CLIENT dmg
# "Marathon-OldMac-server-v1.0.0.dmg" (measured 2026-08-28).
VERSION="$(git describe --tags --always --dirty --match 'release-*' --match 'v[0-9]*' 2>/dev/null || echo "1.11")"
DIST_DIR="$REPO_ROOT/dist"
STAGE_DIR="$REPO_ROOT/dist/staging-dmg"
DMG_NAME="Marathon-OldMac-${VERSION}.dmg"

# Local PPC staging must be reproducible from this checkout.  Historic
# build-host jobs unpacked the three scenario submodules under /tmp, but that
# location is not a repository input and is commonly absent on a clean
# workstation.  Keep it as an explicit override for those jobs while using
# the checked-out submodules by default.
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

	# Info.plist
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

	# Icon. Copy under its OWN filename, not "${GAME_NAME}.icns" -- those
	# coincided for Marathon1/2/3 (Marathon.icns, "Marathon 2.icns", ...)
	# but not for AlephOne/AlephOne.icns (no space) once GAME_NAME became
	# "Aleph One" (with one) for the single-bundle packaging (alephone#13):
	# the file landed in the bundle as "Aleph One.icns" while Info.plist's
	# CFBundleIconFile still said "AlephOne.icns" -- LaunchServices found
	# nothing and showed the default blank icon. Measured 2026-08-28 on
	# a modern Intel Mac, a real human looking at a real Finder icon, not a guess.
	if [ -f "$ICON_SRC" ]; then
		cp "$ICON_SRC" "$APP_DIR/Contents/Resources/$(basename "$ICON_SRC")"
	fi

	# Document icons
	cp "$REPO_ROOT/Xcode/App_Resources/DataFileIcons/"*.icns "$APP_DIR/Contents/Resources/"

	# Bundle the one dynamic dependency ppc doesn't statically link (SDL2 --
	# everything else statically links, see build.sh's fetch step) so the
	# app is self-contained instead of pointing at a bare build-host-
	# absolute path. Measured 2026-08-28 (alephone#5): without this, the fat
	# binary launches fine on machines that happen to share the build host's
	# exact directory layout and crashes with dyld "Library not loaded"
	# everywhere else -- including a modern Intel Mac, the P0 launch-reliability
	# target. Same shape as quakespasm bundling SDL.framework into
	# Contents/MacOS and retargeting to @executable_path.
	#
	# Prefer the fused universal dylib (x86_64+arm64, alephone#17) when
	# build.sh's fat step produced one; fall back to the plain x86_64-only
	# copy for a ppc+x86_64-only build (no arm64 slice built this run).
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
		# The @executable_path retarget itself happens earlier, on each
		# THIN slice (x86_64 in build.sh, arm64 in build-arm64.sh), before
		# either lipo (into the fused universal dylib above) or bundling.
		# Apple's current install_name_tool cannot parse the PPC cross-
		# compiled app slice's load commands at all ("malformed load
		# command 0 (cmdsize is zero)", measured 2026-08-28) and aborts on
		# any fat file containing it, so this never touches the app binary
		# itself. It's safe here because this dylib is its own standalone
		# file with no PPC content -- an x86_64+arm64 fat SDL2 dylib is
		# fine, since install_name_tool parses both of those slices' load
		# commands without issue; ppc is what it can't handle.
	else
		echo "WARNING: $SDL2_DYLIB not found -- x86_64/arm64 slices will crash at" >&2
		echo "  launch off this build host. Run scripts/build.sh x86_64 and/or" >&2
		echo "  scripts/build-arm64.sh first." >&2
	fi

	# Strip any quarantine attribute that hitched a ride on a source asset
	# (icons, data files) before we sign — codesign rejects a quarantined tree.
	# Canonical primitive (old-mac-build-host#34), pinned via shared.sh.
	"$REPO_ROOT/scripts/shared.sh" clear-launch-quarantine.sh "$APP_DIR"

	# Ad-hoc sign so Gatekeeper's assessment on Catalina+ can succeed at all.
	# Without any signature, a quarantined+unsigned app on modern macOS commonly
	# shows "app is damaged and can't be opened, move to trash" (mistaken for
	# corruption) instead of the milder "unidentified developer" prompt. Ad-hoc
	# (-s -) needs no certificate; it does not survive Gatekeeper's online
	# notarization check, but it fixes the false-corruption failure mode.
	# lipo'd ppc/x86_64 fat binaries: codesign signs each slice independently,
	# so this must run after the binary is final, not before lipo.
	# PPC-era systems do not need Gatekeeper support and the legacy port must
	# keep the executable unsigned: signing mutates the exact PPC candidate by
	# adding LC_CODE_SIGNATURE.  Modern-only bundles retain the old signing
	# path.
	#
	# alephone#34: leaving the WHOLE bundle unsigned whenever ppc is present
	# (the old behaviour here) doesn't just miss the Gatekeeper prompt -- on
	# modern macOS RunningBoard refuses to spawn a fully unsigned process at
	# all (measured live on a modern Intel Mac (Sequoia): RBSRequestErrorDomain code 5,
	# "Launchd job spawn failed"), so a ppc-containing release could not be
	# launched at all on any modern host, not merely warned about. Fix: sign
	# only the non-ppc slices of the main executable, leaving the ppc slice's
	# bytes byte-for-byte untouched (its own weak-linking verification, e.g.
	# nm -arch ppc -u vs the 10.3.9 symbol set, depends on those exact bytes).
	# Deliberately does not attempt --deep bundle-level signing (nested
	# dylibs/Info.plist) in the ppc case -- that would try to re-sign the main
	# executable as a whole and reintroduce the same ppc problem; scoped to
	# what's needed to let RunningBoard/AMFI spawn the process (verified live
	# on a modern Intel Mac x86_64; not verified on real arm64 hardware this pass).
	if [ "$BIN_HAS_PPC" = 1 ]; then
		local EXEC_PATH="$APP_DIR/Contents/MacOS/$EXEC_NAME"
		# alephone#40: the workstation's lipo (CLT 27) can no longer name,
		# thin or even list the ppc750 slice, and silently drops it from
		# -create. So never split out ppc at all: thin each non-ppc slice by
		# its own name with llvm-lipo, sign it, and -replace it in place. The
		# ppc slice is not rewritten; verified byte-identical below.
		local LLIPO SLICE TMPD PPC_BEFORE PPC_AFTER REPLACE_ARGS=""
		LLIPO="$(command -v llvm-lipo || true)"
		[ -n "$LLIPO" ] || [ ! -x /opt/homebrew/opt/llvm/bin/llvm-lipo ] || LLIPO=/opt/homebrew/opt/llvm/bin/llvm-lipo
		TMPD="$(mktemp -d "${TMPDIR:-/tmp}/slices.XXXXXX")"
		PPC_BEFORE="$(slice_digest "$EXEC_PATH" 18)"
		if [ -n "$LLIPO" ]; then
			for SLICE in $("$REPO_ROOT/scripts/macho-archs.sh" "$EXEC_PATH"); do
				case "$SLICE" in ppc*) continue ;; esac
				"$LLIPO" "$EXEC_PATH" -thin "$SLICE" -output "$TMPD/$SLICE" 2>>/tmp/codesign-${GAME_NAME// /_}.log \
					&& codesign --force --sign - "$TMPD/$SLICE" 2>>/tmp/codesign-${GAME_NAME// /_}.log \
					&& REPLACE_ARGS="$REPLACE_ARGS -replace $SLICE $TMPD/$SLICE" \
					|| { REPLACE_ARGS=""; break; }
			done
		fi
		if [ -n "$REPLACE_ARGS" ] \
			&& "$LLIPO" "$EXEC_PATH" $REPLACE_ARGS -output "$TMPD/fat" 2>>/tmp/codesign-${GAME_NAME// /_}.log; then
			PPC_AFTER="$(slice_digest "$TMPD/fat" 18)"
			if [ -n "$PPC_BEFORE" ] && [ "$PPC_BEFORE" = "$PPC_AFTER" ]; then
				mv "$TMPD/fat" "$EXEC_PATH" && chmod 755 "$EXEC_PATH"
				echo "[package] PPC slice present; signed $("$REPO_ROOT/scripts/macho-archs.sh" "$EXEC_PATH" | tr ' ' '\n' | grep -v '^ppc' | tr '\n' ' ')only, ppc bytes untouched ($PPC_AFTER)"
			else
				echo "ERROR: ppc slice changed during signing ($PPC_BEFORE -> $PPC_AFTER); refusing to package it" >&2
				exit 1
			fi
		else
			echo "WARNING: per-slice signing failed for $EXEC_PATH (llvm-lipo: ${LLIPO:-not found}), see /tmp/codesign-${GAME_NAME// /_}.log -- leaving fully unsigned" >&2
			# When $LLIPO is empty the loop above never runs, so this log is
			# never created -- cat-ing it unconditionally used to trip set -e
			# and abort the whole package on any host without llvm-lipo (e.g.
			# workstation, arm64, no Homebrew llvm formula).
			[ -f "/tmp/codesign-${GAME_NAME// /_}.log" ] && cat "/tmp/codesign-${GAME_NAME// /_}.log" >&2
		fi
		rm -rf "$TMPD"
	elif codesign --force --deep -s - "$APP_DIR" 2>/tmp/codesign-${GAME_NAME// /_}.log; then
		codesign --verify --verbose=2 "$APP_DIR" 2>&1 | sed 's/^/  [codesign] /'
	else
		echo "WARNING: ad-hoc codesign failed for $APP_DIR, see /tmp/codesign-${GAME_NAME// /_}.log" >&2
		cat "/tmp/codesign-${GAME_NAME// /_}.log" >&2
	fi
}

# alephone#13: one app, not three. The engine's own built-in ScenarioChooser
# (Source_Files/Misc/ScenarioChooser.{h,cpp}) already does exactly this --
# scans the app's own containing folder for a "primary" scenario
# (add_primary_scenario, shell.cpp) plus a Scenarios/ subfolder for
# everything else (add_directory: "assume each visible subdirectory is a
# scenario") and shows a pick screen if it finds more than one. Never wired
# up in this fork's packaging before now -- was building three separate app
# bundles instead, each with its own copy of the engine binary.
#
# Xcode/App_Resources/AlephOne/{AlephOne.icns,Info.plist} is upstream's own
# umbrella identity for exactly this shape (CFBundleName "Aleph One",
# distinct from any one game's), not something invented for this fork.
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

# alephone#5 (real fleet finding, 2026-09-02): package-dmg.sh's own
# quarantine strip below only clears the STAGED files before hdiutil builds
# the DMG. It does nothing for a real user's actual download flow: Safari
# quarantines the .dmg itself, and macOS re-applies com.apple.quarantine to
# copies Finder drags out of a quarantined disk image, independent of
# whatever the files inside carried when the DMG was built. A quarantined
# Aleph One.app then gets silently App-Translocated at launch -- run from a
# hidden read-only /private/var/.../AppTranslocation copy that has none of
# its sibling data files (Map.scen, Scripts/, Scenarios/) next to it, which
# LaunchServices can't tell apart from "person double-clicked the wrong
# thing" (Reproduced live on a modern Intel Mac (Sequoia) against a real Safari
# download: process ran from AppTranslocation, hit
# 'Please be sure the files ... are correctly installed' every launch until
# quarantine was cleared and LaunchServices re-registered -- confirmed fixed
# on the same real machine.)
#
# Ship the actual fix as something a non-technical person can run: a
# double-clickable .command file (Finder runs these in Terminal) INSIDE the
# "Aleph One" folder itself, next to Aleph One.app -- not as a DMG-root
# sibling of that folder (user, 2026-09-02: "the command to fix the game
# should live in the same location as the fat binary"). A DMG-root sibling
# only travels along if the user separately drags it too; most people just
# drag the one game folder they came for. Living inside that folder means
# a single-folder drag always brings it along.
#
# Self-contained, NOT a wrapper around a sidecar copy of
# clear-launch-quarantine.sh: a first attempt shipped that primitive as a
# hidden ".clear-launch-quarantine.sh" file next to this script. Finder
# hides dotfiles by default, so a real user's drag of the *visible* DMG
# items never brought the hidden helper along -- the script had nothing to
# call and failed with "No such file or directory" (measured live
# 2026-09-02, a modern Intel Mac, a real user's real drag-and-drop). Inlining the
# logic removes that failure mode entirely: one visible file, nothing else
# has to survive the drag.
cat > "$STAGE_DIR/Aleph One/Fix Launch Problems.command" << 'FIXEOF'
#!/bin/sh
# Fix Launch Problems.command - clears the macOS "downloaded from the
# internet" flag that can make Aleph One.app launch cut off from its own
# data files (see the README's "If Aleph One.app shows an error" section).
# Safe to run more than once; does nothing if there is nothing to fix.
# Self-contained on purpose -- see package-dmg.sh for why. Lives INSIDE the
# "Aleph One" folder (next to Aleph One.app), not beside it, so a
# single-folder drag always brings it along -- see package-dmg.sh for why.
#
# User request 2026-09-03: don't just silently no-op the xattr/lsregister
# steps on a Mac that never had this problem in the first place -- Gatekeeper
# and the download-quarantine flag this fixes don't exist before OS X 10.7
# Lion, which covers every real PPC target this port ships (10.3.9-10.5) plus
# Snow Leopard Intel machines. Check the OS up front and say so explicitly
# instead of running through motions that happen to do nothing.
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
# -layout SPUD: classic Apple Partition Map, not hdiutil's modern default
# (GPT, with a protective MBR + GUID partition table). GPT postdates every
# PowerPC Mac -- it was introduced for the first Intel Macs (2006) -- so a
# GPT-schemed DMG built with hdiutil's bare default on any host running a
# reasonably modern macOS (verified on 26.x here) fails to mount at all on
# real 10.3.9 Panther hardware ("no mountable file systems"), the project's
# primary target. Tiger 10.4+ can read GPT (it had to, for early Intel Macs),
# which is why this went unnoticed until testing landed on a real G3.
hdiutil create -volname "Marathon Games" \
	-srcfolder "$STAGE_DIR" \
	-ov -format UDZO \
	-fs HFS+ \
	-layout SPUD \
	"$DMG_PATH"

echo "================================================================"
echo "DMG successfully created:"
echo "  $DMG_PATH"
echo "  Size: $(ls -lh "$DMG_PATH" | awk '{print $5}')"
echo "================================================================"
