#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

"$root/scripts/push-status.sh" --dir "$dir" "$root/sample-state.json" >/dev/null
"$root/scripts/push-status.sh" --dir "$dir" running --id t-new --title "Uusi työ" --agent Grok --progress 0.25 >/dev/null
"$root/scripts/push-status.sh" --dir "$dir" complete --id t-new --summary "Valmis nyt" >/dev/null
"$root/scripts/push-status.sh" --dir "$dir" approval --id a-new --title "Hyväksy tämä" --agent Minuutti --detail "Odota" >/dev/null
"$root/scripts/push-status.sh" --dir "$dir" decide --id a-new --decision approved >/dev/null
"$root/scripts/push-status.sh" --dir "$dir" read --id t-new >/dev/null
"$root/scripts/push-status.sh" --dir "$dir" notice --text "Hei saari" >/dev/null

python3 - "$dir" << 'PY'
import json
import sys
from pathlib import Path

doc = json.loads((Path(sys.argv[1]) / "state.json").read_text(encoding="utf-8"))
tasks = {task["id"]: task for task in doc["tasks"]}
assert tasks["t-new"]["status"] == "completed"
assert tasks["t-new"]["summary"] == "Valmis nyt"
assert tasks["t-new"]["read"] is True
assert tasks["katsaus"]["status"] == "running"
approvals = {item["id"]: item for item in doc["approvals"]}
assert approvals["a-new"]["status"] == "approved"
assert approvals["julkaisu"]["status"] == "pending"
assert any(notice["text"] == "Hei saari" for notice in doc["notices"])
print("push-status ok")
PY
