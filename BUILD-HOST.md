# Build host setup — PowerPC toolchain

How builds reach the fleet: shared scripts via `scripts/shared.sh` and the per-script overrides they
need, machine roles, the Apple SDKs to fetch, the GCC 14 pointer, and post-setup checks.
`grep -n '^## '` for sections.

## Shared fleet scripts (build-host#105 pin, alephone#43)

See `docs/SHARED-TOOLS.md`.

## Machine roles

| Machine | OS | Role |
|---|---|---|
| PPC/x86_64 builder (Core 2 mini) | Lion 10.7 | Builds `ppc` (GCC 14 cross, 10.3.9 SDK) and `x86_64` (GCC 7.5, 10.6 floor) |
| i386 builder (Core 2 mini) | Lion 10.7 | Builds `i386` (GCC 14 i686 cross, 10.4u SDK; deps via `scripts/build-deps-i386.sh`) |
| Modern Intel Mac | macOS 15 | Builds the i386 SDL2 (`scripts/build-sdl2-i386.sh`: Apple clang, 10.4u SDK) |
| G3 / G4 / G5 | 10.3.9–10.5.8 | Test targets; Panther is where the 10.3.9 weak-linking trap bites |
| Core 2 minis, modern Intel Mac | 10.6–15 | Intel test targets (`i386` via `arch -i386` on 10.6/10.7) |
| Workstation (Apple Silicon) | current | Builds `arm64` natively; fuses slices with `llvm-lipo`; packages the DMG |

**Do NOT install Xcode on the Panther machines.** Everything targets 10.3.9 through
the 10.3.9 SDK from Xcode 2.5; Panther boxes are test targets only.

## From Apple (developer.apple.com/download/all/, free Apple ID)

1. **Xcode 2.5** — `xcode25_8m2558_developerdvd.dmg` — **essential**.
   Last Xcode for Tiger. Provides GCC 4.0.1 (bootstrap seed), **MacOSX10.3.9.sdk +
   MacOSX10.4u.sdk**, and cctools. Tigerbrew requires it.
   After install verify: `ls /Developer/SDKs` should list both SDKs.
2. **Xcode 3.2.6** — `xcode_3.2.6_and_ios_sdk_4.3.dmg` — only if an Intel Mac runs 10.6.
   Last Xcode with PPC support; 10.4u/10.5/10.6 SDKs.
3. **Xcode 3.1.4** — `xcode314_2809_developerdvd.dmg` — only if building on Leopard.

If a download 404s, `xcodereleases.com/data.json` has current URLs.

## GCC 14 bootstrap on Tiger

The recipe lives in the old-mac-build-host repo (`docs/ppc-cross-gcc14.md`); pin GCC 14 (15 and 16 break darwin8).

## Not from Apple — open source, we fetch these

- Tigerbrew — `github.com/mistydemeo/tigerbrew`
- GCC 14.2.0 — gcc.gnu.org
- SDL **2.0.22** — last pre-ARC release
- `alex-free/panther-sdl2` (2.0.3, 10.3.9+10.4) and `leopard-sdl2` (2.0.6, 10.5)
- Thomas Bernard's `SDL2-2.0.3_OSX_104.patch` — upstream of both
- `macports-legacy-support` — backfills POSIX/libc gaps on 10.4/10.5
- `macos-powerpc/powerpc-ports` — boost 1.76, openal-soft 1.23.1, libsndfile etc.

## Verification after setup

    /opt/gcc14/bin/gcc --version          # expect 14.2.0
    /opt/gcc14/bin/gcc -v 2>&1 | grep Target   # expect powerpc-apple-darwin8
    echo 'int main(){return 0;}' > /tmp/t.c
    /opt/gcc14/bin/gcc -mmacosx-version-min=10.3 -isysroot /Developer/SDKs/MacOSX10.3.9.sdk /tmp/t.c -o /tmp/t
    otool -hv /tmp/t                      # confirm PPC Mach-O
    nm -u /tmp/t                          # undefined symbols must all exist on 10.3.9

The `nm -u` check is the guard against the weak-linking trap: a 10.4-only symbol here
means dyld aborts at launch on a Panther G3, while every test passes on the build host.
