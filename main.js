// Main entry for the wireguard-quick-action GitHub Action.
//
// This file is deliberately THIN. All real logic — apt install, config-file
// writing, and `wg-quick up` — lives in ./wg-up.sh. This file only:
//
//   1. Validates the required WG_CONFIG_FILE input is present.
//   2. Ensures ./wg-up.sh is executable (defensive; some checkouts lose the
//      exec bit, e.g. when the repo is archived + re-extracted).
//   3. Spawns ./wg-up.sh with the secret passed via env var (NOT argv, so
//      the private key never shows up in `ps`).
//   4. Propagates the script's exit code.
//
// Uses only Node.js built-in modules — no npm dependencies, no bundling.

'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');

const SCRIPT = path.join(__dirname, 'wg-up.sh');

// Path the bash script writes to. Kept in sync with wg-up.sh/wg-down.sh via
// the WG_CONFIG_PATH env var, and persisted to GITHUB_STATE so the post step
// can locate it. Must stay under /etc/wireguard: Ubuntu 26.04+ AppArmor
// profile for wg-quick denies reading configs anywhere else, even as root.
const CONFIG_PATH = '/etc/wireguard/wg0.conf';

/** Emit a GitHub Actions error annotation and exit non-zero. */
const failAction = (message) => {
    process.stdout.write(`::error::${message}${os.EOL}`);
    process.exit(1);
};

const main = () => {
    const wgConfig = process.env.INPUT_WG_CONFIG_FILE;

    if (!wgConfig || wgConfig.length === 0) {
        failAction('Input WG_CONFIG_FILE is required but was empty.');
        return;
    }

    // Defensive chmod in case the exec bit didn't survive checkout.
    try {
        fs.chmodSync(SCRIPT, 0o755);
    } catch (err) {
        // Non-fatal: bash will still run the script via `bash <path>`.
        process.stdout.write(
            `[wireguard-quick-action] chmod +x ${SCRIPT} failed (ignored): ${err.message}${os.EOL}`
        );
    }

    // Spawn the bash script. Secret goes through the environment, never argv.
    execFileSync('bash', [SCRIPT], {
        stdio: 'inherit',
        env: {
            ...process.env,
            WG_CONFIG_FILE: wgConfig,
            WG_CONFIG_PATH: CONFIG_PATH,
        },
    });

    // Persist the config path for the post step via GITHUB_STATE. The runner
    // exposes this back as process.env.STATE_wg_config_path in post.js.
    // Key is case-sensitive; must match the STATE_wg_config_path read in post.js.
    const stateFile = process.env.GITHUB_STATE;
    if (stateFile) {
        fs.appendFileSync(stateFile, `wg_config_path=${CONFIG_PATH}${os.EOL}`);
    }
};

try {
    main();
} catch (err) {
    // execFileSync throws on non-zero exit; its .message already includes
    // the failing command. Surface and fail the step.
    failAction(err && err.message ? err.message : String(err));
}
