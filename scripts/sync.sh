#!/bin/sh
# Sync Pi coding-agent config between this repo and the live agent directory.
#
#   scripts/sync.sh status                report every managed path where ./agent and ~/.pi/agent differ
#   scripts/sync.sh pull    [--dry-run]   ~/.pi/agent  ->  ./agent      (save current config)
#   scripts/sync.sh push    [--dry-run]   ./agent      ->  ~/.pi/agent  (restore onto a machine)
#
# Neither direction deletes anything it does not own: push merges, so a resource another repo
# installed in the live directory survives it, and removals are done by hand after reading `status`.
#
# Both directions are reversible: every path a run replaces — a live file push overwrites, a ./agent
# path pull replaces wholesale — is first copied to a temporary backup whose path the run prints.
# `--dry-run` prints, for either direction, exactly which managed paths would be added or changed,
# down to the file, and writes nothing.
#
# The agent directory defaults to ~/.pi/agent; override with PI_CODING_AGENT_DIR.
# Secrets (auth.json, mcp-auth.json), the machine's own model state (models-store.json) and runtime
# state (sessions, installs, caches) are never copied in either direction.
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
agent_dir=${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}
mirror_dir=$repo_dir/agent

# Relative paths that count as configuration. Missing ones are skipped. models-store.json names the
# model endpoints of one machine, so it is not configuration this repo can own: it is Git-ignored and
# kept out of the whitelist, so neither direction can carry it onto another machine.
config_files="settings.json mcp.json models.json keybindings.json SYSTEM.md APPEND_SYSTEM.md"
config_dirs="agents extensions prompts skills themes"

dry_run=0
cmd=${1:-}
case ${2:-} in --dry-run) dry_run=1 ;; esac

copy_one() {
	from=$1
	to=$2
	mkdir -p "$(dirname -- "$to")"
	cp -p -- "$from" "$to"
	printf '  %s\n' "$from"
}

# One managed path as a sync from $1 into $2 would see it: absent, new, or differing.
preview_one() {
	[ -e "$1/$3" ] || return 0
	[ -e "$2/$3" ] || { printf '  add     %s\n' "$3"; return 0; }
	detail=$(diff -qr -- "$1/$3" "$2/$3" 2>&1) || { printf '  change  %s\n' "$3"; printf '%s\n' "$detail" | sed 's#^#      #'; return 0; }
	printf '  same    %s\n' "$3"
}

preview() {
	printf 'dry run: %s -> %s\n' "$1" "$2"
	for p in $config_files $config_dirs; do preview_one "$1" "$2" "$p"; done
	printf 'nothing copied; run "%s %s" to apply\n' "$0" "$cmd"
}

# ./agent is another machine's source of truth, so what pull replaces is kept, not dropped.
backup_one() {
	[ -e "$mirror_dir/$1" ] || return 0
	cp -Rp -- "$mirror_dir/$1" "$backup_dir/$(basename -- "$1")"
}

pull_files() {
	for f in $config_files; do
		[ -f "$agent_dir/$f" ] || continue
		copy_one "$agent_dir/$f" "$mirror_dir/$f"
	done
}

pull_dirs() {
	for d in $config_dirs; do
		if [ -d "$agent_dir/$d" ]; then
			rm -rf -- "$mirror_dir/$d"
			cp -Rp -- "$agent_dir/$d" "$mirror_dir/$d"
			printf '  %s/\n' "$agent_dir/$d"
		fi
	done
}

do_pull() {
	[ -d "$agent_dir" ] || { echo "no agent directory at $agent_dir" >&2; exit 1; }
	if [ "$dry_run" -eq 1 ]; then preview "$agent_dir" "$mirror_dir"; return 0; fi
	mkdir -p "$mirror_dir"
	backup_dir=$(mktemp -d "${TMPDIR:-/tmp}/pi-agent-backup.XXXXXX")
	for p in $config_files $config_dirs; do backup_one "$p"; done
	pull_files
	pull_dirs
	echo "pull complete: $agent_dir -> $mirror_dir"
	echo "replaced ./agent paths (if any) saved in $backup_dir"
}

push_files() {
	for f in $config_files; do
		[ -f "$mirror_dir/$f" ] || continue
		[ -f "$agent_dir/$f" ] && { cp -p -- "$agent_dir/$f" "$backup_dir/$f"; printf '  kept previous %s\n' "$agent_dir/$f"; }
		copy_one "$mirror_dir/$f" "$agent_dir/$f"
	done
}

push_dirs() {
	for d in $config_dirs; do
		if [ -d "$mirror_dir/$d" ]; then
			[ -d "$agent_dir/$d" ] && { cp -Rp -- "$agent_dir/$d" "$backup_dir/$d"; printf '  kept previous %s/\n' "$agent_dir/$d"; }
			mkdir -p "$agent_dir/$d"
			cp -Rp -- "$mirror_dir/$d/." "$agent_dir/$d/"
			printf '  %s/\n' "$mirror_dir/$d"
		fi
	done
}

do_push() {
	[ -d "$mirror_dir" ] || { echo "no mirror directory at $mirror_dir" >&2; exit 1; }
	if [ "$dry_run" -eq 1 ]; then preview "$mirror_dir" "$agent_dir"; return 0; fi
	mkdir -p "$agent_dir"
	backup_dir=$(mktemp -d "${TMPDIR:-/tmp}/pi-agent-backup.XXXXXX")
	push_files
	push_dirs
	echo "push complete: $mirror_dir -> $agent_dir"
	echo "previous files (if any) saved in $backup_dir"
	echo "run /reload inside pi, or restart it, to pick up the changes."
}

drift=0

# A managed path that exists on only one side: the other harness's resources, or a removal.
missing_side() {
	[ -e "$mirror_dir/$1" ] && echo "  $1: missing from the live directory" || echo "  $1: missing from ./agent"
	drift=$((drift + 1))
}

# One managed path present on both sides is reported once, with the detail diff, when they disagree.
status_diff() {
	detail=$(diff -qr -- "$mirror_dir/$1" "$agent_dir/$1" 2>&1) && return 0
	printf '  %s\n' "$1"
	printf '%s\n' "$detail" | sed 's#^#      #'
	drift=$((drift + 1))
}

status_path() {
	[ -e "$mirror_dir/$1" ] || [ -e "$agent_dir/$1" ] || return 0
	if [ ! -e "$mirror_dir/$1" ] || [ ! -e "$agent_dir/$1" ]; then missing_side "$1"; return 0; fi
	status_diff "$1"
}

do_status() {
	[ -d "$agent_dir" ] || { echo "no agent directory at $agent_dir" >&2; exit 1; }
	[ -d "$mirror_dir" ] || { echo "no mirror directory at $mirror_dir" >&2; exit 1; }
	for p in $config_files $config_dirs; do status_path "$p"; done
	[ "$drift" -eq 0 ] && echo "in sync: $mirror_dir and $agent_dir agree" || { echo "drift: $drift managed path(s) differ; push, pull, or remove by hand"; exit 1; }
}

case $cmd in
	status) do_status ;;
	pull) do_pull ;;
	push) do_push ;;
	*)
		echo "usage: $0 status | pull [--dry-run] | push [--dry-run]" >&2
		exit 2
		;;
esac
