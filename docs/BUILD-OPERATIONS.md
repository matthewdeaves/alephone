# Build and fleet operations

## Build
`scripts/build.sh` selects a free build host. PPC dependencies exist only on the PPC builder, so set `BUILD_HOSTS` to it (name in the build-host docs); `BUILD_HOST=` bypasses the lock. The i386 slice, `build-deps-i386.sh` and `check-sdk-symbols.sh` with `ARCH=i386` run on the hosts `scripts/shared.sh fleet-hosts.sh --cap i386-cross` lists (`ALEPHONE_I386_BUILD_HOSTS` and `ALEPHONE_I386_LINK_HOST` override that). `build-sdl2-i386.sh` also needs `ALEPHONE_SDL_I386_BUILD_HOST`, a modern Intel Mac with Apple clang and the 10.4u SDK (name in the build-host docs). Each dependency prefix is built once per host by its driver (`scripts/build-deps-ppc.sh`, `build-deps-i386.sh`, `build-deps-intel.sh`; each claims its host). `build.sh` never runs them: it checks the prefix's `libopenal.a` and `libSDL2_ttf.a` (ppc, i386, intel GCC path) and exits naming the driver to run first. Shared helpers: `scripts/lib-fleet.sh`. Host setup: `BUILD-HOST.md`; PPC dependencies and SDL2 floor: `.claude/rules/ppc-facts.md`; crash lessons: `docs/ppc-lessons.md`; plan: `PORTING-PPC.md`.

## Autotools output
`configure`, `Makefile.in` and `aclocal.m4` are not committed and the Macs have no recent autoconf. `scripts/gen-autotools.sh <out.tar>` makes them in a docker container; unpack the tar in the tree `build.sh` runs from, and pass it to `arm64-lease.sh bundle` as `ARM64_AUTOTOOLS`, so every slice and the stamp see the same files.

## arm64 slice
`scripts/build-arm64.sh` builds it on an Apple Silicon Mac with Homebrew. On a leased macOS VM (no internet, builds under /tmp, wiped afterwards) use `scripts/arm64-lease.sh`: `bundle` stages the source and the pinned tarballs (`scripts/arm64-pins.sh`) on the Linux box, `run` ships them, builds offline (`build-deps-arm64.sh`, then `build-arm64.sh` in vendor mode), fetches `alephone-arm64`, its SDL2 dylib and the source stamp, and wipes the VM. Needs `ARM64_AUTOTOOLS`; about 12 to 20 minutes.

## Package and deploy
`scripts/package-dmg.sh` creates the DMG. Deploy and smoke use the pinned tools through `scripts/shared.sh deploy-dmg.sh` and `scripts/shared.sh smoke-dmg.sh`. Shared-tool overrides (`BENCH_ADAPTER`, `DMG_PORT_CONF`, full DMG path) are in `docs/SHARED-TOOLS.md`.

## Bench
The port adapter is `scripts/bench-adapter.sh`. Reach evidence tools through `scripts/shared.sh`; `BENCH_ADAPTER=scripts/bench-adapter.sh` selects the adapter. VM staging and the one-claim command sequence are in `docs/VM-TIGER.md`.

## Claim failure story

Never pipe `pick-bench-host.sh --acquire`; `| tail` hid a failed acquisition on 2026-09-23. The incident is in `INCIDENTS.md`.
