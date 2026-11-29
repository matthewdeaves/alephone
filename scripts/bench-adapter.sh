#!/usr/bin/env bash
# bench-adapter.sh -- alephone's port adapter for bench-evidence.sh (docs/bench-evidence.md in old-mac-build-host).
# Port-owned. Launch shape as bench-fps.sh: fullscreen, sound off, Marathon 2 L00 demo film, -l so a headless launch keeps focus.
# Always invoke as: BENCH_ADAPTER="$REPO_ROOT/scripts/bench-adapter.sh" scripts/shared.sh bench-evidence.sh <host> <round> ...
#
# Env: ALEPHONE_BENCH_TARGET (fps target, 60), ALEPHONE_BENCH_LOG_SECS (fps-log window, 2),
#   ALEPHONE_BENCH_SECS (run length, 12), ALEPHONE_BENCH_FILM (demo film under Marathon 2/Demos, L00),
#   ALEPHONE_BENCH_QUIT_GRACE (seconds the game outlives the run so evidence ssh calls see it live, 20),
#   ALEPHONE_BENCH_FORCE_CLASSIC (1 = classic GL; default 1 on an emulator host, else unset).
# An emulator host is slower and noisier: raise SECS and QUIT_GRACE (docs/VM-TIGER.md).

# shellcheck disable=SC2034  # read by bench-evidence.sh after it sources this file
PORT=alephone
# Absolute, not $HOME-relative: our install is always at root /Applications
# (fleet policy), never $HOME/Applications. Needed build-host#107 upstream
# (fixed) before this was readable at all.
# shellcheck disable=SC2034  # read by bench-evidence.sh after it sources this file
INSTALL_BIN='/Applications/Aleph One/Aleph One.app/Contents/MacOS/Aleph One'

_ao_paths() {
	local app_dir="/Applications/Aleph One"
	AO_EXEC="$app_dir/Aleph One.app/Contents/MacOS/Aleph One"
	AO_DATA="$app_dir/Scenarios/Marathon 2"
	AO_DEMOS="$AO_DATA/Demos"
	AO_FILM="$AO_DEMOS/${ALEPHONE_BENCH_FILM:-L00}.filA"
	AO_APP_DIR="$app_dir"
}

_ao_run_home() { echo '$HOME/oldmac/alephone/bench-evidence'; }
_ao_log_path() { echo '$HOME/oldmac/alephone/bench-evidence/game.log'; }

# Runs CMD (a string) on $1=host: locally (workstation) or over ssh.
_ao_sh() {
	local host="$1" cmd="$2"
	if [ "$host" = workstation ]; then
		bash -c "$cmd"
	else
		ssh -o BatchMode=yes -o ConnectTimeout=15 "$host" "$cmd"
	fi
}

# Runs the game for the whole bench window, then leaves it live for QUIT_GRACE (alephone#45: 6s raced
# bench-evidence.sh's post-return ssh calls on a G5); launch-game.sh's watchdog stops it.
bench_launch() {
	local host="$1" round="$2" workdir="$3"
	_ao_paths
	local target="${ALEPHONE_BENCH_TARGET:-60}"
	local log_secs="${ALEPHONE_BENCH_LOG_SECS:-2}"
	local secs="${ALEPHONE_BENCH_SECS:-12}"
	local quit_grace="${ALEPHONE_BENCH_QUIT_GRACE:-20}"
	local force_classic=""
	local launcher
	launcher="$(dirname "${BASH_SOURCE[0]}")/shared.sh"
	local classic_default=0
	local vm_hosts
	vm_hosts="$("$launcher" fleet-hosts.sh --role vm)" || { echo "bench-adapter.sh: fleet-hosts.sh --role vm failed" >&2; return 1; }
	printf '%s\n' "$vm_hosts" | grep -qxF "$host" && classic_default=1
	[ "${ALEPHONE_BENCH_FORCE_CLASSIC:-$classic_default}" = 1 ] && force_classic="ALEPHONE_FORCE_CLASSIC_GL=1 "

	# build-host#147 / alephone#53: the game is started by the shared
	# launch-game.sh (refuses if any game already runs on the host; its guest
	# watchdog TERMs the game after --max-secs, which replaces the old detached
	# quit subshell, so nothing leaks even if the caller dies). The launcher
	# script execs the game, so the pid reported is the game itself.
	local rhome; rhome="$(_ao_sh "$host" 'echo $HOME')"
	local remote_dir="$rhome/oldmac/alephone/bench-evidence"
	local remote_log="$remote_dir/game.log"

	if ! _ao_sh "$host" "[ -x '$AO_EXEC' ] && [ -f '$AO_FILM' ]"; then
		echo "BENCH FAIL: install or demo film missing" > "$workdir/log.txt"
		echo "EXIT=127"; echo "PID="
		return 0
	fi
	_ao_sh "$host" "rm -rf '$remote_dir'; mkdir -p '$remote_dir/home' && cat > '$remote_dir/launch.sh'" <<EOL
cd '$AO_APP_DIR' && HOME='$remote_dir/home' ALEPHONE_FPS_LOG=$log_secs ALEPHONE_FPS_TARGET=$target ${force_classic}exec '$AO_EXEC' -s --no-chooser -Q -l '$AO_DEMOS' '$AO_DATA' '$AO_FILM' > '$remote_log' 2>&1 < /dev/null
EOL
	local launch_out pid="" alive=no exitc=1
	if launch_out="$("$launcher" launch-game.sh "$host" alephone --max-secs $((secs + quit_grace + 5)) -- sh "$remote_dir/launch.sh" 2>"$workdir/launch-game.err")"; then
		pid="$(printf '%s\n' "$launch_out" | awk '/^PID /{print $2}')"
		sleep "$secs"
		if _ao_sh "$host" "kill -0 $pid 2>/dev/null"; then alive=yes; exitc=0; fi
	else
		exitc=$?
	fi
	if ! _ao_sh "$host" "cat '$remote_log'" > "$workdir/log.txt" 2>"$workdir/log-fetch.err"; then
		echo "BENCH FAIL: could not read $remote_log on $host: $(cat "$workdir/log-fetch.err")" >> "$workdir/log.txt"
		exitc=1
	fi
	[ -s "$workdir/launch-game.err" ] && cat "$workdir/launch-game.err" >> "$workdir/log.txt"

	grep '^fps-log: [0-9]' "$workdir/log.txt" 2>/dev/null | sed 1d | awk '{print $2}' > "$workdir/stats.txt"
	echo fps > "$workdir/stats.unit"

	# build-host#135/alephone#50: $workdir is already bench-evidence.sh's own
	# bundle dir, never this repo's tree, so a peer-run bench here never left
	# uncommitted output -- but mirror the raw log into BENCH_OUT_DIR (the
	# bundle's port-out/) too when set, so the bundle carries a self-contained
	# copy instead of port-out/ being empty for this adapter.
	if [ -n "${BENCH_OUT_DIR:-}" ]; then
		cp "$workdir/log.txt" "$BENCH_OUT_DIR/round-$round.log" || { echo "bench-adapter.sh: could not copy the log to $BENCH_OUT_DIR" >&2; exitc=1; }
	fi

	echo "EXIT=${exitc:-unknown}"
	[ "$alive" = yes ] && echo "PID=$pid" || echo "PID="
}

# Sums the "ticks N" delta field across every completed fps-log window seen
# so far (alephone#42: a frozen/paused scene keeps drawing at a steady fps
# with 0 world ticks, so fps alone can't tell live from paused -- this can).
# Older installs without the ticks field (pre-21f3761f) never match the awk
# condition, so this reads back empty on them: still exercises the check,
# just with no signal on those installs, never a false pass.
bench_liveness() {
	local host="$1"
	local log_path; log_path="$(_ao_log_path)"
	_ao_sh "$host" "awk '/^fps-log: [0-9]/ && \$(NF-1) == \"ticks\" { t += \$NF } END { if (t != \"\") print t+0 }' \"$log_path\" 2>/dev/null"
}

# Reads back the one-time window-open line. renderer=/resolution= are on
# every install (manager ask, old-mac-build-host#109 comments: report
# resolution so a fullscreen/WxH mismatch fails --requested, the halflife
# bug). fps_target= only appears on installs with 3d35e96f (screen.cpp
# printing get_fps_target(), so an ALEPHONE_FPS_TARGET override shows up
# here as the run's actual effective target, not just the raw preference
# value the older gl-tier line reports) -- absent, not fabricated, on an
# older install.
bench_effective_config() {
	local host="$1"
	local log_path; log_path="$(_ao_log_path)"
	local line; line="$(_ao_sh "$host" "grep -m1 '^fps-log: window' \"$log_path\" 2>/dev/null")"
	printf '%s\n' "$line" | sed -n 's/^fps-log: window [0-9]*s, renderer \([a-z]*\), \([0-9]*x[0-9]*\).*/renderer=\1\nresolution=\2/p'
	printf '%s\n' "$line" | sed -n 's/.*fps_target \([0-9]*\)$/fps_target=\1/p'
	_ao_sh "$host" "grep -m1 '^GL_RENDERER:' \"$log_path\" 2>/dev/null" | sed -n 's/^GL_RENDERER: /gl_renderer=/p'
}
