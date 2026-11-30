#!/bin/sh
# scripts/source-stamp-excludes.sh - Excludes for source stamp calculation in alephone.
# Prose and the arm64 build and lease scripts never reach the ppc or intel binaries, so editing them keeps every built slice current.
export SOURCE_STAMP_EXCLUDES='.git
*.o
*.a
*.la
*.deps
.deps/
build/
benchmarks/
dist/
.claude/
.agents/
.gemini/
alephone
alephone-ppc
alephone-i386
alephone-x86_64
data/Scenarios
*.md
arm64-lease.sh
arm64-lease-vm.sh
arm64-pins.sh
build-arm64.sh
build-deps-arm64.sh
gen-autotools.sh
test-tooling.sh
package-dmg.sh'
