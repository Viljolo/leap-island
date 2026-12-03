#!/usr/bin/env bash
# Push a status update into ~/.agent-island/state.json.
# Examples are in the README. This wrapper just runs the Python helper.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$here/island_state.py" "$@"
