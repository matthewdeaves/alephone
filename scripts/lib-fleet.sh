# lib-fleet.sh - sourced by the workstation-side build scripts; needs REPO_ROOT set.
# shellcheck shell=bash
# Gives them SSH_OPTS, build-host claim/release, and the i386 host choice.
# No host is named here: the i386 cross builder is the fleet table's
# i386-cross capability (ALEPHONE_I386_BUILD_HOSTS overrides it); every other
# slice uses the picker's own default list.

SSH_OPTS="${SSH_OPTS:--o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=4}"; export SSH_OPTS
BUILD_HOST_CLAIMED=0

# fleet_acquire_build_host LABEL: no-op when BUILD_HOST is already set (the caller holds the claim).
fleet_acquire_build_host() {
	[ -z "${BUILD_HOST:-}" ] || return 0
	export BENCH_LOCK_CLAIM="${BENCH_LOCK_CLAIM:-$$.$(date +%s).${RANDOM:-0}}"
	BUILD_HOST="$(BUILD_LOCK_WAIT="${BUILD_LOCK_WAIT:-900}" \
		"$REPO_ROOT/scripts/shared.sh" pick-build-host.sh --acquire "$1")" || {
		echo "$(basename "$0"): no free build host; see scripts/shared.sh pick-build-host.sh --status" >&2
		exit 1
	}
	BUILD_HOST_CLAIMED=1
	echo "[claim] build host: $BUILD_HOST"
}

# fleet_release_claim: use as `trap fleet_release_claim EXIT`; says so when the release fails.
fleet_release_claim() {
	[ "$BUILD_HOST_CLAIMED" = 1 ] || return 0
	"$REPO_ROOT/scripts/shared.sh" pick-build-host.sh --release "$BUILD_HOST" >/dev/null 2>&1 ||
		echo "$(basename "$0"): FAILED to release the claim on $BUILD_HOST (check scripts/shared.sh pick-build-host.sh --status)" >&2
}

# fleet_hosts ARGS: the fleet table query (fleet-hosts.sh), aliases one per line.
fleet_hosts() { "$REPO_ROOT/scripts/shared.sh" fleet-hosts.sh "$@"; }

# fleet_require_i386_hosts: the i686 cross compiler lives on the i386-cross
# hosts only; sets BUILD_HOSTS to them.
fleet_require_i386_hosts() {
	local hosts="${ALEPHONE_I386_BUILD_HOSTS:-}"
	[ -n "$hosts" ] || hosts="$(fleet_hosts --cap i386-cross | tr '\n' ' ')"
	[ -n "${hosts// /}" ] || {
		echo "$(basename "$0"): no i386-cross host in the fleet table (set ALEPHONE_I386_BUILD_HOSTS)" >&2
		exit 2
	}
	export BUILD_HOSTS="$hosts"
}

# fleet_is_vm HOST: true when HOST is an emulator host (fleet role vm).
fleet_is_vm() { fleet_hosts --role vm | grep -qxF "$1"; }
