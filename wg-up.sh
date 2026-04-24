#!/usr/bin/env bash
#
# wg-up.sh — install WireGuard tooling and bring up a tunnel described by the
# config contents in the $WG_CONFIG_FILE environment variable.
#
# Contract:
#   IN : $WG_CONFIG_FILE  — full text of a wg-quick config (required).
#   IN : $WG_CONFIG_PATH  — path to write the config to (optional, default
#                           ./wg0.conf). Kept symmetric with wg-down.sh so
#                           main.js/post.js can share the path via
#                           GITHUB_STATE.
#   OUT: $WG_CONFIG_PATH  — written with mode 0600 in the current directory
#                           (typically $GITHUB_WORKSPACE when invoked from
#                           the action wrapper).
#   OUT: a running wg0 interface via `sudo wg-quick up $WG_CONFIG_PATH`.
#
# Invoked by: main.js (the thin JS wrapper for the GitHub Action).
#
# Safety:
#   - `set -euo pipefail`   fail fast on errors and unset variables.
#   - The secret is read from an env var (not argv) so it is not visible in
#     `ps` listings.
#   - `wg0.conf` is chmod 0600 before it ever contains the private key.

set -euo pipefail

log() { printf '[wg-up] %s\n' "$*"; }

# --- Validate required input ------------------------------------------------
if [ -z "${WG_CONFIG_FILE:-}" ]; then
    printf '::error::WG_CONFIG_FILE env var is required but was empty.\n' >&2
    exit 1
fi

WG_CONFIG_PATH="${WG_CONFIG_PATH:-./wg0.conf}"

# --- Install wireguard + resolvconf (idempotent) ----------------------------
# Skip the apt dance entirely when both binaries are already on PATH. This
# keeps local re-runs fast and avoids an unnecessary `apt-get update` round
# trip on self-hosted runners that bake the packages into the image.
if command -v wg-quick >/dev/null 2>&1 && command -v resolvconf >/dev/null 2>&1; then
    log 'wg-quick and resolvconf already installed; skipping apt.'
else
    log 'installing wireguard + resolvconf via apt...'
    sudo apt-get update
    # `sudo env VAR=val` is required because sudo strips the caller env by
    # default; DEBIAN_FRONTEND must reach apt-get to suppress interactive
    # prompts on packages that pull in tzdata/etc transitively.
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y \
        --no-install-recommends \
        wireguard resolvconf
fi

# --- Write the config with tight permissions --------------------------------
# Create the file with a restrictive umask BEFORE writing the secret so the
# private key never briefly exists world-readable on disk.
umask 077
printf '%s' "$WG_CONFIG_FILE" > "$WG_CONFIG_PATH"
chmod 600 "$WG_CONFIG_PATH"

log "wrote $WG_CONFIG_PATH ($(wc -c < "$WG_CONFIG_PATH") bytes, mode 0600)"

# --- Bring the tunnel up ----------------------------------------------------
log "running: sudo wg-quick up $WG_CONFIG_PATH"
sudo wg-quick up "$WG_CONFIG_PATH"

log 'tunnel up.'
