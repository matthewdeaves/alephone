# Aleph One old-Mac port

Marathon 1/2/Infinity on the current Aleph One engine, forked from `Aleph-One-Marathon/alephone`: one fat binary, ppc (10.3.9 target, 10.4 fallback), i386, x86_64, arm64 (matrix in `PORTING-PPC.md`); scenarios are submodules in `data/Scenarios/`.

## Traps
- Never PR or push branches upstream; the maintainer refuses porting patches (see PORTING-PPC.md).
- Never pipe picker acquisition; `| tail` hid a failed claim (see INCIDENTS.md, 2026-09-23).
- PPC deps exist only on the PPC builder: set `BUILD_HOSTS` to it (name in the build-host docs); `BUILD_HOST=` skips the lock (see docs/BUILD-OPERATIONS.md).
- Audit PPC undefined symbols against 10.3.9 before launch; one newer symbol makes dyld abort on a G3 (see PORTING-PPC.md).
- Treat `std::locale` facet calls as PPC crash suspects (see docs/ppc-lessons.md).
- Client tags use `vX.Y.Z`; server tags use `server-vX.Y.Z`; delete old releases without `--cleanup-tag` (see docs/RELEASE.md, BUGFIXES #9).
- QEMU VM (`scripts/shared.sh fleet-hosts.sh --role vm`): one claim via `pick-bench-host.sh --run`, deploy, smoke, bench and screendump inside it (see docs/VM-TIGER.md).
- Issues: do not file or track GitHub issues or tickets. Fix obvious work in a commit or PR; record a fixed bug in BUGFIXES.md and a failed experiment in INCIDENTS.md; anything that needs Matt (a decision, a device check, a real-hardware test) goes in the session's final report.
- Each agent works in its own git worktree (`git worktree add`); never run tests or commit in a checkout another agent is using, because they would run over, or commit, that agent's unfinished changes.

## Where to look
- Docs → `docs/README.md`
- Build → `docs/BUILD-OPERATIONS.md`, `BUILD-HOST.md`
- Deploy → `docs/BUILD-OPERATIONS.md`, `docs/SHARED-TOOLS.md`
- Smoke → `docs/BUILD-OPERATIONS.md`
- Bench → `docs/BUILD-OPERATIONS.md`
- Tests → `docs/TESTS.md`
- Release → `docs/RELEASE.md`
- History → `BUGFIXES.md`, `INCIDENTS.md`, `docs/archive/`
- VM → `docs/VM-TIGER.md`
- Server → `SERVER.md`
- Upstream engine docs (Lua, MML, netgame) → `docs/`

## Gate
- Own git worktree per agent. Run `git config core.hooksPath .githooks` once per clone.
- Push with `scripts/push.sh` (runs `tests/gate.sh` first, then `git push`; a plain `git push` runs the gate in `.githooks/pre-push`). The gate is hermetic: tooling fixture tests, `tests/test-standard.sh` (pin, shared.sh identical to the pin, controls.tsv, shims, no `--handoff`, DMGs HFS+/SPUD) and shellcheck (docker; SKIP without it).
- Release DMGs: `scripts/package-dmg.sh` runs the controls gate (fail = no DMG) and `scripts/notary-precheck.sh` (output saved beside the DMG, attach it to the draft); notarisation policy is in `docs/RELEASE.md`.
