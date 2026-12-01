#!/usr/bin/env bash
# gate.sh - the pre-push gate: hermetic (no fleet host, no network). Runs the tooling fixture
# tests, the port-standard checks, and shellcheck (via docker, SKIP when docker is absent).
# Engine (C++) tests are CI's job. usage: tests/gate.sh   (exit 0 = pass)
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
rc=0
echo "== tests/test-tooling.sh"; bash tests/test-tooling.sh || rc=1
echo "== tests/test-standard.sh"; bash tests/test-standard.sh || rc=1
echo "== shellcheck -S warning (same set as CI job tooling)"
if command -v shellcheck >/dev/null 2>&1; then
	shellcheck -S warning scripts/*.sh tests/test-tooling.sh tests/test-standard.sh tests/gate.sh || rc=1
elif command -v docker >/dev/null 2>&1; then
	docker run --rm --init -v "$ROOT:/mnt:ro" -w /mnt koalaman/shellcheck-alpine:stable \
		shellcheck -S warning scripts/*.sh tests/test-tooling.sh tests/test-standard.sh tests/gate.sh || rc=1
else
	echo "SKIP shellcheck (neither shellcheck nor docker installed)"
fi
[ "$rc" -eq 0 ] && echo "gate: PASS" || echo "gate: FAIL"
exit "$rc"
