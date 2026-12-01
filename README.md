# Aleph One: old-Mac port

A fork of [Aleph One](https://github.com/Aleph-One-Marathon/alephone), the open-source engine for Bungie's Marathon, Marathon 2 and Marathon Infinity, built as one fat app for PowerPC, Intel and Apple Silicon Macs, from Mac OS X 10.3.9 Panther to current macOS.

## Latest release

[Latest release](https://github.com/matthewdeaves/alephone/releases/latest), disk image `AlephOne-<version>-Classic-Mac.dmg`. One DMG covers every supported Mac.

From 1.2.3 the app is signed with a Developer ID and notarised by Apple. Earlier releases are ad-hoc signed only.

A headless dedicated server is released separately as `server-v*`; see [`SERVER.md`](SERVER.md).

## Supported Macs

| Slice | Minimum OS | Covers |
|---|---|---|
| `ppc` | Mac OS X 10.3.9 | G3, G4, G5 (no AltiVec assumed) |
| `i386` | Mac OS X 10.4.4 | Core Solo / Core Duo Macs |
| `x86_64` | Mac OS X 10.6 | Core 2 Duo and later |
| `arm64` | macOS 11 | Apple Silicon (M1 and later) |

Release 1.2.2 was played on real hardware on G3 (10.3.9, 10.4.11), G4 (10.4.11), G5 (10.3.9, 10.4.11, 10.5.8), Intel (10.6.8, 10.7.5) and Apple Silicon (macOS 27). Not run on hardware: the `i386` slice on 10.4 to 10.6, `x86_64` on 10.5, and any 32-bit-only Core Solo/Duo Mac. Early Intel Macs with GMA 950 graphics are slow.

## Game data

Included. The Marathon, Marathon 2 and Marathon Infinity scenario data ships in the DMG; nothing needs to be supplied. (In the source tree the scenarios are git submodules in `data/Scenarios/`; clone with `--recurse-submodules`.)

## Install

1. Open the DMG and drag the `Aleph One` folder (not only the app) to `/Applications`.
2. Double-click `Aleph One.app` in that folder and pick Marathon, Marathon 2 or Marathon Infinity. Each scenario keeps its own saves and preferences.
3. On macOS 10.12 or later, if the game cannot find its data or will not open, double-click `Fix Launch Problems.command` in the folder once (right-click, Open, the first time), then open the app again. Fallback: System Settings > Privacy & Security > Open Anyway.

## Controls and fullscreen

| Action | Keys |
|---|---|
| Move forward / back | W / S |
| Sidestep left / right | A / D |
| Turn left / right | LEFT / RIGHT, mouse |
| Look up / down | UP / DOWN, mouse |
| Recenter view | V |
| Glance left / right | Q / E |
| Fire | MOUSE1, SPACE |
| Second trigger | MOUSE2, LEFT SHIFT |
| Previous / next weapon | F / R, mouse wheel |
| Action (open, activate) | TAB |
| Auto map | M |
| Run / swim | LEFT CTRL |
| Menu | ESC |

Mouse look is on and not inverted. Marathon has no jump or crouch. The full table is in [`docs/CONTROLS.md`](docs/CONTROLS.md).

The game starts fullscreen at the desktop's current resolution, without a display mode switch. Cmd-Return or Alt-Enter toggles windowed.

## Differences from upstream

- One fat binary; `ppc` and `i386` cross-compile with pinned GCC 14 toolchains, `x86_64` with GCC 7.5, `arm64` natively.
- Hardware OpenGL by default. GPUs without shader support, or measured too slow with it (Radeon 9600, GMA 950), use the classic fixed-function renderer. The software renderer is a manual option and the fallback when no GL context can be created.
- Pinned dependencies: boost 1.76.0 and openal-soft 1.23.1.
- Fixes for bugs found on real hardware are in [`BUGFIXES.md`](BUGFIXES.md).

## Build

Upstream's instructions apply to Linux, Windows and vcpkg-based macOS builds; see [upstream's README](https://github.com/Aleph-One-Marathon/alephone#readme). For the PowerPC, Intel and Apple Silicon fat build see [`PORTING-PPC.md`](PORTING-PPC.md), [`docs/BUILD-OPERATIONS.md`](docs/BUILD-OPERATIONS.md), [`BUILD-HOST.md`](BUILD-HOST.md) and [`docs/RELEASE.md`](docs/RELEASE.md).

## License

[GPL v3](COPYING), as upstream Aleph One. Credit: the [Aleph One developers](https://github.com/Aleph-One-Marathon/alephone) and Bungie, which released the scenario data for free use.
