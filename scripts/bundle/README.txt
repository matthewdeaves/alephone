Aleph One — Marathon 1, 2, & Infinity for Mac OS X

On macOS 10.12+ (incl. Apple Silicon), if the game cannot find its data or will not open, run "Fix Launch Problems.command" (in the Aleph One folder) once.
Controls: see CONTROLS.txt in the Aleph One folder.

Universal Fat Binary spanning PowerPC (10.3.9 Panther / 10.4 Tiger / 10.5 Leopard), Intel (10.4 through 10.7+) and Apple Silicon (11+).

INSTALL
-------
1. Drag the "Aleph One" folder (not just the .app) to your Desktop or
   Applications folder, or anywhere else you like -- it is self-contained: the
   Marathon, Marathon 2 and Marathon Infinity data live inside it.
2. Double-click Aleph One.app inside that folder. A scenario picker shows
   Marathon, Marathon 2 and Marathon Infinity. Each remembers its own saved
   games and preferences separately.

If it shows an error about 'Map', 'Shapes', 'Images' or 'Sounds', or does
nothing at all when double-clicked, see TROUBLESHOOTING below.

GATEKEEPER (modern macOS)
-------------------------
The bundle is ad-hoc signed (no paid Apple Developer ID), so macOS quarantines
whatever you download. The first time you run anything from a new location --
the app, or the fix script below -- right-click it and choose Open instead of
double-clicking. Not needed on Panther / Tiger / Leopard / Lion, which predate
Gatekeeper.

TROUBLESHOOTING: errors about 'Map', 'Shapes', 'Images', 'Sounds' / path under AppTranslocation
----------------------------------------------------------------------------------------------
Only possible on macOS 10.12 Sierra or later. This means Aleph One.app still
carries the quarantine flag from being downloaded, and macOS ran it from a
temporary sandboxed copy instead of its real folder, so it can't see its own
data files next to it. Fix: open the "Aleph One" folder and right-click "Fix
Launch Problems.command", choose Open once (see GATEKEEPER above), then try
Aleph One.app again. Or from Terminal, inside that same folder:
    xattr -dr com.apple.quarantine .
This only needs doing once per copy of the game.

On Panther, Tiger, Leopard or Lion this cannot happen -- those all predate
App Translocation -- so "Fix Launch Problems.command" isn't needed there.
Running it anyway is safe: it checks the OS version itself and tells you so
instead of working through steps that would only ever be a no-op.

DISPLAY
-------
Aleph One starts fullscreen at the desktop's current resolution (no display
mode switch). Cmd-Return or Alt-Enter toggles windowed mode. Controls: see
CONTROLS.txt in the Aleph One folder.
