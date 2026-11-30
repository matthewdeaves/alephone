#!/bin/sh
# Fix Launch Problems.command - clears the macOS "downloaded from the
# internet" flag that can make Aleph One.app launch cut off from its own
# data files (App Translocation -- see the README's TROUBLESHOOTING
# section). Safe to run more than once; does nothing if there is nothing to
# fix. Same behaviour as the other ports' "Fix Launch Problems.command" (user,
# 2026-09-02: "it should just run from same location as the fat binary...
# make it like how the others work") -- no copy to ~/Applications, no
# install step, just fixes the folder you already put it in, wherever that
# is.
#
# Self-contained on purpose, NOT a wrapper around a sidecar copy of
# clear-launch-quarantine.sh: a hidden ".fix-support/" helper does not
# survive a real user's drag of only the visible "Aleph One" folder items
# (Finder hides dotfiles by default) -- same failure alephone hit live on
# 2019 iMac, 2026-09-02: "No such file or directory" because the hidden
# helper never came along. Inlining the logic removes that failure mode.
#
# Lives INSIDE the "Aleph One" folder, next to Aleph One.app, not beside
# it at the DMG root: a single-folder drag always brings it along, where a
# DMG-root sibling only travels if the user drags it separately -- and most
# people just drag the one game folder they came for.
set -eu
cd "$(dirname "$0")"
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

# The bug this script fixes (App Translocation silently running Aleph One.app
# from a randomized sandbox path, cut off from its own data files) was introduced in
# macOS 10.12 Sierra. Below that -- every PowerPC OS, and Intel through Lion --
# it cannot happen, so running this would only ever be a no-op that looks like
# it did something. Say so instead and stop, matching the user's own report,
# 2026-09-03: silently no-op'ing through steps that don't apply is worse than
# an explicit "you don't need this."
os_version="$(sw_vers -productVersion 2>/dev/null || echo 0)"
os_major="$(echo "$os_version" | cut -d. -f1)"
os_minor="$(echo "$os_version" | cut -d. -f2)"
needs_fix=1
case "$os_major" in
	''|*[!0-9]*) needs_fix=1 ;;	# couldn't read a version -- don't skip on a guess
	*)
		if [ "$os_major" -lt 10 ]; then
			needs_fix=0
		elif [ "$os_major" -eq 10 ]; then
			case "$os_minor" in
				''|*[!0-9]*) : ;;	# 10 with no readable minor -- don't skip on a guess
				*) [ "$os_minor" -lt 12 ] && needs_fix=0 ;;
			esac
		fi
		;;
esac

if [ "$needs_fix" = 0 ]; then
	echo "This Mac is running macOS $os_version, which is older than macOS 10.12"
	echo "Sierra -- the version that introduced the \"downloaded from the internet\""
	echo "App Translocation behavior this script fixes. It can't happen on this Mac,"
	echo "so there is nothing for this script to do."
	echo
	echo "You don't need this. Just double-click Aleph One.app."
	echo
	printf 'Press Return to close this window...'
	read -r _
	exit 0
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
xattr -dr com.apple.quarantine "$TARGET" >/dev/null 2>&1 || true
find "$TARGET" 2>/dev/null | while IFS= read -r f; do
	xattr -d com.apple.quarantine "$f" >/dev/null 2>&1 || true
done

if [ "$had_flag" = 1 ]; then
	echo "Cleared the download flag."
else
	echo "Nothing to fix -- no download flag was set."
fi

# Force LaunchServices to re-register: a stale registration can make Finder
# open the wrong copy, independent of the quarantine flag.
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
