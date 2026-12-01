# Release namespaces and inputs

## Tags
Client tags are `vX.Y.Z`; server tags are `server-vX.Y.Z`. The collision and first server-package omissions are recorded under #9 in `BUGFIXES.md`.
Delete old releases without `--cleanup-tag`.
Retention and promotion follow the fleet release procedure in POLICY.

## Checks
Package with `scripts/package-dmg.sh`; build, deploy and smoke inputs are in `docs/BUILD-OPERATIONS.md`. PPC symbol checks and engine tests are in `docs/TESTS.md`. `SERVER.md` describes the existing `standalone_hub` server.

## Notarisation
The Developer ID flow is in old-mac-build-host `docs/notarization.md`; follow it, do not restate it here. In short:
- PlayBook signs on Matt's Mac (Developer ID, hardened runtime, timestamp). No certificates live on build hosts or VMs.
- A ppc-only Mach-O inside a bundle fails notarisation: fuse a stub Intel slice or ship it outside the bundle.
- i386 and x86_64 slices must be linked against a 10.9 or later SDK with an honest SDK record (never edit the sdk field with `vtool`); arm64 needs an 11.0 or later SDK and a signature.
- Dylib compatibility versions must not exceed what the OS at the slice's minos ships. The i386 slice's libiconv (compat 7.0.0 against Tiger's 5.0.0) is the known case.
- Attach the `notary-precheck` output to every draft, and do not hand a draft whose precheck fails to PlayBook.
- Ad-hoc builds are not notarisable. They ship as Classic-Mac DMGs. The DMG carries no launch-fix helper: notarised apps find their data without one.
