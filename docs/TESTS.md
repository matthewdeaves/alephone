# Test entry points

## Engine tests
`tests/replay_film_test.cpp` supplies Catch2 endian and replay tests. `.github/workflows/ci-build.yml` runs on pushes and PRs; the Linux configure step enables them with `--with-catch2`.

## Build tooling tests
`tests/gate.sh` is the pre-push gate (`scripts/push.sh`): it runs `tests/test-tooling.sh`, `tests/test-standard.sh` and shellcheck.

`tests/test-tooling.sh` runs without a Mac: `macho-archs.sh` on fixture headers, `build.sh` usage, the source-stamp exclude lists and the stamp itself, `shared.sh` pin errors, `check-sdk-symbols.sh` argument handling, the `lib-fleet.sh` claim/release/i386-host helpers (fake picker), and a guard that no script names a machine or `/Users/mini`. CI job `tooling` runs it plus `shellcheck -S warning scripts/*.sh`.

## PPC and runtime checks
`scripts/check-sdk-symbols.sh` audits linked binaries against the 10.3.9 SDK. Use `nm -arch ppc -u` for the undefined-symbol inspection. `docs/BUILD-OPERATIONS.md` maps installed smoke and benchmark tools.
