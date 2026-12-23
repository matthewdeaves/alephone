# Supported Macs in detail

| Slice | Minimum OS | Covers |
|---|---|---|
| `ppc` | Mac OS X 10.3.9 | G3, G4, G5 (no AltiVec assumed) |
| `i386` | Mac OS X 10.4.4 | Core Solo / Core Duo Macs |
| `x86_64` | Mac OS X 10.6 | Core 2 Duo and later |
| `arm64` | macOS 11 | Apple Silicon (M1 and later) |

Release 1.2.2 was played on real hardware on G3 (10.3.9, 10.4.11), G4 (10.4.11), G5 (10.3.9, 10.4.11, 10.5.8), Intel (10.6.8, 10.7.5) and Apple Silicon (macOS 27). Not run on hardware: the `i386` slice on 10.4 to 10.6, `x86_64` on 10.5, and any 32-bit-only Core Solo/Duo Mac. Early Intel Macs with GMA 950 graphics are slow.

## Differences from upstream

- One fat binary; `ppc` and `i386` cross-compile with pinned GCC 14 toolchains, `x86_64` with GCC 7.5, `arm64` natively.
- Hardware OpenGL by default. GPUs without shader support, or measured too slow with it (Radeon 9600, GMA 950), use the classic fixed-function renderer. The software renderer is a manual option and the fallback when no GL context can be created.
- Pinned dependencies: boost 1.76.0 and openal-soft 1.23.1.
- Fixes for bugs found on real hardware are in [`BUGFIXES.md`](../BUGFIXES.md).

## Signing

From 1.2.3 the app is signed with a Developer ID and notarised by Apple. Earlier releases are ad-hoc signed only.
