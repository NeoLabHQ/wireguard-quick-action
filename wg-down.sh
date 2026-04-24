#!/usr/bin/env bash
#
# wg-down.sh — tear down the WireGuard tunnel created by wg-up.sh.
#
# Contract:
#   IN : $WG_CONFIG_PATH  — path to the wg config written by wg-up.sh.
#                           Optional; defaults to ./wg0.conf.
#                           If the file is absent, this script is a no-op
#                           (the `up` phase likely never ran; nothing to undo).
#
# Invoked by: post.js at the END OF THE JOB (via `runs.post` in action.yml),
# which runs on success, failure, and cancellation.
#
# Safety:
#   - `set -u` + `set -o pipefail` for variable-use discipline, but NOT
#     `set -e` — we deliberately want to continue past a failing wg-quick
#     down so the post step never masks a real upstream job failure.
#   - The `wg-quick down` line is explicitly guarded with `|| true`.

set -uo pipefail

log() { printf '[wg-down] %s\n' "$*"; }

WG_CONFIG_PATH="${WG_CONFIG_PATH:-./wg0.conf}"

if [ ! -f "$WG_CONFIG_PATH" ]; then
    log "$WG_CONFIG_PATH not found; nothing to tear down."
    exit 0
fi

log "running: sudo wg-quick down $WG_CONFIG_PATH"
# `|| true` so a failed teardown (e.g. interface was never brought up, or
# the runner already reclaimed the netns) does NOT fail the post step and
# thereby mask an earlier, more informative job failure.
sudo wg-quick down "$WG_CONFIG_PATH" || {
    rc=$?
    log "wg-quick down exited $rc (continuing, teardown is best-effort)"
}

log 'teardown complete.'
exit 0
