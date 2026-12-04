#!/usr/bin/env bash
# Keep the original entry point available for existing checkouts.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BRAINLAB_SETUP_USE_DEFAULTS=1 exec bash "$REPO_ROOT/install/setup.sh" "$@"
