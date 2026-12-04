#!/usr/bin/env bash
# Copy a päiväbriiffi JSON file (dashboard projektit.json schema) to the
# local Leap Island feed. Usage:
#   ./scripts/push-briefing.sh /path/to/projektit.json
#   ./scripts/push-briefing.sh /path/to/projektit.json --dir /custom/folder
set -euo pipefail
src="${1:-}"
if [[ -z "$src" || "$src" == --* ]]; then
  echo "Käyttö: $0 /polku/projektit.json [--dir kansio]" >&2
  exit 1
fi
shift || true
dir="${HOME}/.agent-island"
if [[ "${1:-}" == --dir && -n "${2:-}" ]]; then
  dir="$2"
fi
python3 -m json.tool "$src" >/dev/null
mkdir -p "$dir"
tmp="$(mktemp "$dir/briefing.XXXXXX.json")"
cp "$src" "$tmp"
mv "$tmp" "$dir/briefing.json"
echo "Briiffi kirjoitettu: $dir/briefing.json"
