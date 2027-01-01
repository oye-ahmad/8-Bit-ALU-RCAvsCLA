#!/usr/bin/env bash
# usage: scripts/run_one.sh <config name without .json>
# Runs LibreLane on configs/<name>.json; results go to runs/<name>.
# Set LIBRELANE_DIR if your LibreLane checkout is not in ~/librelane.
set -euo pipefail
export PATH=/nix/var/nix/profiles/default/bin:$PATH
E=$(cd "$(dirname "$0")/.." && pwd)
cd "${LIBRELANE_DIR:-$HOME/librelane}"
nix-shell shell.nix --run "cd '$E' && librelane --run-tag '$1' --design-dir '$E' configs/$1.json"
