# Bugfixes

Search by date or keyword; entries are newest first.
Archive: `docs/archive/BUGFIXES.md`.
Dates added to undated accounts identify their recorded evidence or first Git record, not a newly inferred incident date.

## 2026-12-23 SDL clock overflow on PowerPC
Symptom: `SDL_GetTicks` jumped back to near zero after 7 to 17 minutes on PowerPC (sooner on a faster timebase), so waits and animations could freeze.
Cause: PowerPC `mach_timebase_info` has a numer of about 1e9, so elapsed * numer overflowed 64 bits in SDL's `src/timer/unix/SDL_systimer.c`.
Fix: `scripts/build-sdl2-ppc.sh` pins SDL `804049d8` (tag `retro/panther-ppc-timer-fix-v3`), which does the sum in double.
Evidence: a numeric check over 30 days at five PowerPC clock rates has no jump and no error above 1 ms, and the fixed SDL compiles with the 10.3.9 SDK. Released builds up to today still have the old SDL; the next release needs its PowerPC slices rebuilt.

## 2026-12-01 package-dmg.sh drove the DMG host without claiming it
Symptom: with `ALEPHONE_DMG_HOST` set, `scripts/package-dmg.sh` ssh'd and rsynced to a fleet Tiger Mac with no claim, so it could run over another session on that Mac; old-mac-build-host's gate (`tests/test-bench-lock.sh`, "a script drives a fleet machine without claiming it") failed on it for every checkout.
Fix: the script re-execs itself under `scripts/shared.sh pick-bench-host.sh --run "$ALEPHONE_DMG_HOST"` (guarded by `RETRO_BENCH_LOCK`), the same pattern as the other ports' make-dmg.sh; without `ALEPHONE_DMG_HOST` nothing changes.

## 2026-12-01 Lion: the Dock drew over the fullscreen window
Symptom: on Lion 10.7.5, -f (and the default desktop fullscreen) showed the scenario chooser and the game with the menu bar hidden but the Dock drawn over the bottom edge.
Root cause: SDL 2.0.22's Cocoa backend uses a Lion fullscreen Space by default on 10.7+ (allow_spaces, SDL_HINT_VIDEO_MAC_FULLSCREEN_SPACES). In that mode the Dock showed over our window. NSApp setPresentationOptions: from the engine did not change it (tried first, no effect).
Fix: system_prefer_legacy_fullscreen() (csalerts_darwin.cpp / csalerts.mm) sets SDL_VIDEO_MAC_FULLSCREEN_SPACES=0 before SDL_Init on Darwin 11 and 12 (Lion, Mountain Lion) only, never overriding a value the user already set. SDL's legacy path puts a shielding-level window over the Dock and menu bar.
Evidence: 1.2.2 binary on Lion, default vs SDL_VIDEO_MAC_FULLSCREEN_SPACES=0: Dock present vs absent, in the chooser and in game. 10.9 and later were not observed with the bug and are left on SDL's default.

## 2026-11-30 TERM/INT/HUP: deferred quit, never the "quit without saving?" dialog
Fleet rule (one TERM stops a game, never KILL a GL game on a PowerPC Mac) needs every game to quit on one TERM. Aleph One relied on SDL's TERM/INT handler posting SDL_QUIT: the scenario chooser and menus quit, but in a single-player game SDL_QUIT opens the "quit without saving?" dialog, so a TERMed game stayed up for good and HUP (no SDL handler) killed it with no teardown. Fix in Source_Files/shell.cpp: TERM/INT/HUP handlers only set a flag and chain to SDL's handler (re-armed, since SDL 2.0.3 re-installs its own with signal()); main_event_loop ends a game in progress with _close_game (no dialog) and then quits. Probe before the fix: v1.2.1 at the chooser on a Tiger G4 quit on one TERM. Test: tests/test-tooling.sh compiles the handler block.

## package-dmg.sh history (moved from comments)
alephone#9: a bare `git describe` named a client DMG after the server-v1.0.0 tag on the same commit; `--match 'release-*' --match 'v[0-9]*'` fixes it (2026-08-28).
alephone#13: one Aleph One.app, not three; the icon is copied under its own filename because "Aleph One.icns" no longer matched CFBundleIconFile "AlephOne.icns" and Finder showed the blank icon.
alephone#5: the fat binary crashed with dyld "Library not loaded" off the build host, so SDL2 is bundled into Contents/Frameworks. Safari quarantines the DMG and Finder re-applies the flag, so a quarantined app was App-Translocated away from its data files; "Fix Launch Problems.command" ships inside the "Aleph One" folder (a DMG-root sibling or a hidden helper did not survive a drag) and is self-contained. install_name_tool cannot parse the PPC slice ("cmdsize is zero"), so it runs only on the thin x86_64/arm64 slices and the standalone dylib.
alephone#34: fully unsigned bundles are refused by RunningBoard on modern macOS ("Launchd job spawn failed"), so the non-ppc slices are signed and the ppc slice stays byte-identical. alephone#40: the workstation's lipo cannot list or thin ppc, so llvm-lipo thins, signs and -replaces each non-ppc slice. A signing failure now fails the package, and the slices dir is removed by one EXIT trap.
`-layout SPUD`: hdiutil's default GPT image does not mount on Panther ("no mountable file systems").

## alephone#11 PPC link flags: why -force_load and the unexport deny-list (moved from build.sh)
Symptom: Leopard AudioToolbox/CoreAudio/OpenGL re-export the system libstdc++.6.dylib, so libstdc++ symbols resolved cross-image into it (bad vtable, EXC_BAD_INSTRUCTION; 188 lazy binds).
Fix: -static-libstdc++ -static-libgcc plus -Wl,-force_load of libstdc++.a/libgcc.a, and -unexported_symbols_list scripts/ppc-libstdcxx-unexport-list.txt (a deny-list of std::/__gnu_cxx::/__cxxabiv1::, global operator new/delete, and Itanium std abbreviations such as _ZTVSi).
Not an allow-list: -exported_symbols_list (only _main) crashed Tiger at startup (dyld __keymgr_dwarf2_register_sections needs a libgcc symbol exported).
Regenerate the list (nm -m snapshot; see its header) when the flags, toolchain or libstdc++.a change, and re-verify with a DYLD_PRINT_BINDINGS trace, not just a rebuild.

## alephone#47 Radeon 9700 (R300): shader renderer 0.1 fps, now auto-picks classic GL
Symptom: 0.1 fps on the QEMU VM host (G4 + Radeon 9700 PRO, Tiger; qemu#10). sprite/wall.frag branch per-pixel; R300 -> CPU (PPEmulatorRun).
Fix: screen.cpp known_bad_shader_gpu GL_RENDERER match (alephone#16) adds "Radeon 9700". package-dmg.sh: guard `cat` of absent lipo log.
Verified the QEMU VM host, no override: gl-tier 0 picked, 30.3/60.3/139.1 fps; check-sdk-symbols.sh PASS (530 strong, 0 weak).
Real G5 iMac (Leopard 10.5.8, reports "Radeon 9600"): classic picked unforced, 30.3/59.9/59.8 fps, no regression.
Caveat: the literal "Radeon 9700" match is VM-evidence-only; no real 9700/9800/X300-X600 card was available.

## alephone#45 bench-evidence.sh read INVALID on slow real hosts despite a live, verified run
Symptom: "liveness did not advance" / "frames byte-identical" on a G5 iMac while fps-log showed continuous gameplay.
Cause: bench-adapter.sh bench_launch quit the game 6s after returning; ssh/hash/capture/ping overhead ate 3-8s on Leopard PPC.
Fix: hardcoded 6s replaced by tunable ALEPHONE_BENCH_QUIT_GRACE, default 20s. Confirmed with a 30s direct unwrapped run.

## alephone#39 Intel GMA 950 Macs ran at about 1 fps by default (also alephone#30)
Cause: GPU advertises GLSL so shader renderer was chosen, but it has no hardware vertex shaders (GL 1.4).
Intel mini (Lion, 800x600, uncapped, x86_64+i386): shader 0.6-1.8 fps (0.9-1.8 s frames), classic 6.8-6.9 fps (~150 ms).
Fix: added "GMA 950" to the classic-GL GPU list beside "Radeon 9600"; covers every Core Solo/Duo Mac the i386 slice targets.

## alephone#39 Film/file passed on command line hung macOS startup before the window opened
Symptom: app frontmost, menu bar only, ignored Quit; blocked fps benches. sample: main thread in SDL_Init, modal alert never drew.
Cause: SDL Cocoa_RegisterApp calls [NSApp finishLaunching] before its delegate exists; argv taken as documents, NSDocumentClass empty.
Fix: NSTreatUnknownArgumentsAsOpen=NO before SDL_Init (system_disable_argv_document_open, csalerts_darwin.cpp), plain objc-runtime C.
A/B on a modern Intel Mac: v1.1.0 stuck in runModal, 0 fps; fixed build replayed the film at 114 fps, tier 2.

## alephone#34 Release candidate could not launch on modern macOS when fat binary had a ppc slice
Found on modern Intel Mac (Sequoia) smoke check. Cause: package-dmg.sh shipped bundle fully unsigned if ppc present; RunningBoard refuses (code 5).
Isolation: a signed, ppc-stripped copy of the same binary launched fine.
Fix: thin out ppc, ad-hoc codesign the rest, lipo the untouched ppc slice back (sha256-identical before/after).
Verified real deploy + LaunchServices launch on a modern Intel Mac (SMOKE PASS, alive 10s+).
Caveat: not verified on real arm64 hardware.

## alephone#16 PPC/Leopard ATI R300: shader renderer ~0.5 fps despite full GLSL reported
Real G5 iMac (Radeon 9600/RV351) unplayable; G4 mini (older GPU, classic renderer) "played lovely". Two causes:
1) Shader floor/ceiling + viewer sprite used GL_POLYGON (28% in gleFallbackBegin); GL_TRIANGLE_FAN/GL_QUADS (675a0ea6), small gain.
2) Sprite GLSL (Shader::S_Sprite) ran in driver software interpreter (gldLLVMFPTransformFallback, glvmInterpretFPTransformFour).
Fix: screen.cpp GL_RENDERER "Radeon 9600" forces classic Rasterizer_OGL_Class/OGL_Render.cpp; ALEPHONE_FORCE_CLASSIC_GL=1 overrides.
verified real G5 iMac: no fallback hits in sample, playtest "totally playable". Other R300 parts (9500-9800, X300-X800) unconfirmed.

## alephone#11 PPC/Leopard: two 100%-reproducible SIGILL crashes on every launch (from alephone#5)
Real G5 iMac (10.5.8), crash-reporter Binary Images; both fixed, verified by 15s+ direct runs.
1) boost iptree less_nocase std::toupper(ch, locale): GCC14 PPC miscompiles. scripts/patches/boost-1.76.0-less_nocase-no-locale.patch.
2) istream>>(short&) via stream_translator: system libstdc++.6.dylib (via AudioToolbox etc.) wins. Fix: -Wl,-force_load libstdc++.a/libgcc.a
Then unresolved: `malloc: *** error ... Non-aligned pointer being freed` (also Marathon 1); suspect PPC struct-alignment/big-endian bug.
Follow-up: the -unexported_symbols_list entry (also alephone#11) below.

## alephone#5 x86_64 slice: `dyld: Library not loaded` on every machine but the build host
Found on a modern Intel Mac (Sequoia). Cause: linked libSDL2-2.0.0.dylib by absolute path ~/oldmac/sdl2-x86_64/lib/...; other deps static.
Fix: build.sh fetches the .dylib and retargets its load command to @executable_path on the THIN slice before lipo.
Must precede lipo: current install_name_tool fails on the ppc slice ("malformed load command 0 (cmdsize is zero)").
package-dmg.sh bundles the dylib into Contents/Frameworks/ (same shape as quakespasm's SDL.framework).

## alephone#9 package-dmg.sh version string collided between client and server tags
Symptom: with server-v1.0.0 on the same commit, client DMG was named Marathon-OldMac-server-v1.0.0.dmg.
Cause: `git describe --tags --always --dirty` picks nearest tag regardless of namespace.
Fix: restrict each script's `git describe --match` to its namespace (release-*/v[0-9]* client, server-v* server).

## alephone#9 First server-v1.0.0 shipped with no systemd unit and a fabricated CLI usage doc
Caught by retro-server-infra pre-deploy. README.txt -p/-n/-m/-g never existed; real usage (standalone_hub_main.cpp) is one positional port.
Fix: added systemd/alephone-server.service, deliberately without console-FIFO-on-fd-3 (standalone_hub never reads stdin).
Caveat: not self-hosting; a real client must still complete a GUI-only "gatherer" handshake before a match, unscripted.

## alephone#5 DMGs could not mount on real 10.3.9 Panther (also alephone#7)
Error: `hdiutil: attach failed - no mountable file systems`. Cause: `hdiutil create` defaults to GPT (2006, Intel Macs); Tiger+ reads it.
Fix: `hdiutil create ... -layout SPUD` (Apple Partition Map).
Verified on real 10.3.9 before (fails) and after (mounts); Tiger and later still mount it.

## alephone#6 Every DMG was software-renderer-only on every architecture
Cause: scripts/build.sh hardcoded --disable-opengl for both the ppc and x86_64 configure runs (not PPC-only).
Fix: drop the flag, let configure auto-detect.

## alephone#6 PPC cross-compile with OpenGL on pulled dispatch/dispatch.h (absent pre-10.6)
Cause: configure.ac Darwin OpenGL block hardcodes -F/System/Library/Frameworks, shadowing the 10.3.9 SDK with host CoreFoundation.
Fix: removed the explicit path; plain -isysroot (already set) resolves SDK frameworks (verified empirically).

## alephone#6 PPC link with OpenGL: GL_EXT_framebuffer_object, GL2 status symbols not in 10.3.9 stub
Fix 1: OGL_Shader.cpp mixed ARB and core-GL2 calls; now glGetObjectParameterivARB/glGetInfoLogARB/glDeleteObjectARB (mixing is UB anyway).
Fix 2: OGL_FBO.cpp EXT_framebuffer_object has no ARB fallback; resolved via SDL_GL_GetProcAddress with a safe no-op fallback.
Also closes a latent crash: Rasterizer_Shader.cpp constructs FBOSwapper unconditionally with no capability check.

## alephone#6 PPC cross-build sometimes regenerated aclocal.m4/configure with absent aclocal-1.18
Cause: rsync loses autotools dependency-order mtimes; without AM_MAINTAINER_MODE the regen rules are always live.
Fix: scripts/build.sh touches sources older and generated files newer right after rsync, for ppc and x86_64.

## alephone#5 DMG packaging had no code signing or quarantine handling
Symptom: unsigned app on modern macOS commonly shows false "app is damaged, move to trash".
Fix: package-dmg.sh adds ad-hoc `codesign --force --deep -s -` + quarantine stripping (clear-launch-quarantine.sh, old-mac-build-host).
Verified: a modern Intel Mac (Sequoia) went from launching nothing to a running process via LaunchServices `open`.
Caveat: `spctl -a -vv` still says rejected (no Developer ID/notarization, out of scope); one-time right-click-Open remains.

## 2026-09-28 deploy-dmg.sh/smoke-dmg.sh remote-shell portability bugs on real fleet OSes
`set -o pipefail` errors on Tiger bash 2.05b and leaves -e/-u unset: dropped. `open -g` on Tiger/Panther drops the path arg: dropped.
`pgrep` absent pre-Leopard: use `ps -Awww -o command= | grep` (www avoids COMMAND truncation and false "not running").
Bare `osascript ... to quit` launches X then hangs: gate on process confirmed running.
`open` over SSH launches nothing on Tiger/Panther (Chess.app control): FAIL there is no proof of a packaging bug; use console double-click.

## alephone#2 Game died at launch when SDL2 was built --disable-joystick
Cause: shell.cpp passed SDL_INIT_JOYSTICK|SDL_INIT_GAMECONTROLLER in one SDL_Init, exit(1) on failure (fleet PPC SDL trees lack joystick).
Fix: retry SDL_Init without joystick flags and log it; gamepads work iff the SDL2 slice supports them.
Verified against a real --disable-joystick SDL 2.30.10 ("SDL not built with joystick support", retry succeeds).

## 2026-09-28 Autotools build on macOS never linked the Cocoa platform files
Cause: csalerts_sdl.cpp/cspaths_sdl.cpp need csalerts.mm/cspaths.mm symbols; Makefile.am listed them only as EXTRA_; Darwin links failed.
Fix: new TARGET_DARWIN automake conditional in configure.ac adds them to libcseries_a_SOURCES on *-darwin*.
Matters because the PPC cross build uses autotools, not Xcode (upstream builds macOS only via Xcode).

## alephone#11 Leopard libstdc++ collision: -unexported_symbols_list deny-list replaced allow-list
Superseded first try -Wl,-exported_symbols_list (4ab82a53; fixed Leopard, crashed Tiger at startup): docs/archive/BUGFIXES-superseded.md.
Final fix: deny-list of libstdc++.a/__gnu_cxx/__cxxabiv1 symbols, scripts/ppc-libstdcxx-unexport-list.txt (~11.2k, `nm -m`); libgcc.a kept.
Real hw: G5 iMac (Leopard) 0 libstdc++.6.dylib cross-image binds (was 188), 45s soak, no malloc warnings; a G4 mini (Tiger) 18s/45s, no crash.
Residual risk: ~200 reverse binds (~istream/~ostream, string _Rep, locale facet ids) now hit SYSTEM libstdc++; no crash seen.
Synthetic repro missed this; recorded on alephone#11, not called fully fixed.

## 2026-09-28 deploy-dmg.sh aborted on a G3 (Panther 10.3.9) before quarantine-clear
Cause: `hdiutil detach <mountpoint-path>` always fails there ("No such file or directory"); by device node works. `set -eu` aborted.
Diagnosed by buildhost with `bash -x`. Effect: apps copied but never quarantine-cleared.
Fix: quarantine-clear now runs before detach; detach uses device node from `mount` first, falls back to path, warns instead of aborting.

## alephone#17 arm64 slice: configure.ac linked -framework AGL, gone from Xcode 26 SDK
Error: `ld: framework 'AGL' not found`. AGL is unused Carbon-era (remaining Source_Files hits are changelog comments); SDL2 owns GL context.
Fix: probe with a real AC_LINK_IFELSE check; older PPC/Intel SDKs still link AGL, only sysroots lacking it (arm64) drop it.

## 2026-09-28 arm64 slice: openal-soft 1.25.2 -Werror=function-effects vs Xcode 26 CoreAudioTypes
Cause: openal-soft enables it on clang >= 20; clang 21 header trips coreaudio.cpp inputProc lambdas ("'nonblocking' ... type conversion").
Removing the lambdas' noexcept did not help (diagnostic concerns the target C function-pointer type).
Fix: forced HAVE_WFUNCTION_EFFECTS off in the dependency's CMakeLists.txt, not engine code.

## alephone#15 a modern Intel Mac as x86_64 build host: shared GCC 7.5 bootstrap toolchain fails on Sequoia
Error: bundled ld `ld: library 'System' not found` (toolchain exists to build the PPC cross-compiler on Lion, not app code).
Fix: build.sh x86_64 branch probes for a working link at runtime, else native clang + Homebrew.
Fallback deployment-target floor is 10.9 (GCC path 10.6): asio needs __thread TLS, fails at -mmacosx-version-min=10.6.

## 2026-09-28 G3 (10.3.9): SDL_OpenFPFromBundleOrFallback called NSAutoreleasePool drain
Crash: EXC_BREAKPOINT in _NSRaiseError via _objc_msgForward (unrecognized selector); ScenarioChooser::add_scenario -> SDL_RWFromFile.
Cause: -drain is 10.4+ (Panther Foundation 6.3.6 lacks it). Bug was in panther-sdl2 (fleet SDL 2.0.3 fork), not alephone source.
Fix: swapped to -release there (same without ObjC GC); ppc slice's SDL2 rebuilt.
Verified on the same real G3: reaches scenario chooser and plays, no new crash report.

## alephone#24 EXC_BREAKPOINT in NSWindow setContentSize/Cocoa_SetWindowFullscreen, G4 mini Tiger
2026-09-03. Cause: shell.cpp SDL_WINDOWEVENT_FOCUS_GAINED "Mojave" workaround toggled SDL_SetWindowFullscreen off/on on all Apple builds.
Traps in -[NSWindow _setFrameCommon:display:stashSize:] on Tiger AppKit (not GCC14); scmode_fullscreen="false" predated it.
Fix: gate on sysctlbyname("kern.osrelease") Darwin major >= 18 (Mojave+).
Verified real G4 mini: ppc slice lipo'd into deployed fat binary, --nogl + scenario dir alive 25s+ (crashed ~1s before), clean SIGTERM.

## alephone#21 App Translocation on fresh DMG download: "Map, Shapes, Images, Sounds ... (error -1)"
2026-09-02, a modern Intel Mac. Cause: app kept com.apple.quarantine, so macOS ran a read-only AppTranslocation/<uuid>/d/ copy apart from data files.
get_data_path(kPathDefaultData) in cspaths_darwin.cpp uses CFBundleCopyBundleURL(), which breaks there.
Fix, package-dmg.sh, 3 passes: db8549f0 hidden dotfile sidecar (lost on drag), b2fe710f inlined clear+lsregister -f, 94d9dc20 in app dir.
Shipped release-20260902-fat-5; deployed + smoke-tested on a modern Intel Mac (quarantine cleared, launched).
Open: app needed two launch attempts after the fix script; not root-caused.

## 2026-12-01 The DMG no longer ships "Fix Launch Problems.command"
Decision (Matt): notarised apps find their data without the helper, tested on a modern Mac with other ports. Removed scripts/bundle/Fix-Launch-Problems.command, its copy step in package-dmg.sh, and the troubleshooting text in the in-DMG README.txt (now: drag the folder, add data, open the app, approve the usual download prompt on 10.12+). The fleet's own clear-launch-quarantine step in package-dmg.sh stays (codesign needs a clean tree). Engine slices are unchanged; only packaging files changed after the 290492ace952 source stamp was taken.
