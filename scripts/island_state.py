#!/usr/bin/env python3
"""Update Leap Island's local state file.

The default path is ~/.agent-island/state.json. Pass --dir to use another folder.
Writes are atomic, so the menu-bar app sees a complete JSON document.
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

TASK_STATUS = {
    "running": "running",
    "in_progress": "running",
    "in-progress": "running",
    "active": "running",
    "working": "running",
    "completed": "completed",
    "complete": "completed",
    "done": "completed",
    "success": "completed",
    "succeeded": "completed",
    "failed": "failed",
    "failure": "failed",
    "error": "failed",
}

APPROVAL_STATUS = {
    "pending": "pending",
    "waiting": "pending",
    "needs_approval": "pending",
    "approval": "pending",
    "approved": "approved",
    "approve": "approved",
    "accepted": "approved",
    "rejected": "rejected",
    "reject": "rejected",
    "denied": "rejected",
    "declined": "rejected",
}

NOTICE_LEVEL = {
    "info": "info",
    "information": "info",
    "success": "success",
    "ok": "success",
    "done": "success",
    "warning": "warning",
    "warn": "warning",
    "error": "warning",
    "danger": "warning",
}


def now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def fresh() -> dict:
    return {"updatedAt": now_iso(), "tasks": [], "approvals": [], "notices": []}


def fail(message: str) -> None:
    raise SystemExit(message)


def require_text(value: object, message: str) -> str:
    if not isinstance(value, str) or not value.strip():
        fail(message)
    return value.strip()


def canonical_status(raw: object, table: dict[str, str], label: str) -> str:
    if not isinstance(raw, str):
        fail(f"Tuntematon tila: {raw}")
    key = raw.strip().lower()
    if key not in table:
        fail(f"Tuntematon tila: {raw}")
    return table[key]


def normalize(doc: object) -> dict:
    if not isinstance(doc, dict):
        fail("Juurielementin pitää olla objekti.")
    tasks = doc.get("tasks", [])
    approvals = doc.get("approvals", [])
    notices = doc.get("notices", doc.get("notifications", []))
    if not isinstance(tasks, list) or not isinstance(approvals, list) or not isinstance(notices, list):
        fail("tasks, approvals ja notices pitää olla listoja.")
    for task in tasks:
        if not isinstance(task, dict):
            fail("Tehtävä ei ole objekti.")
        require_text(task.get("id"), "Tehtävältä puuttuu id.")
        require_text(task.get("title"), "Tehtävältä puuttuu otsikko.")
        require_text(task.get("agent"), "Tehtävältä puuttuu agentti.")
        task["status"] = canonical_status(task.get("status"), TASK_STATUS, "tehtävä")
        if "progress" in task and task["progress"] is not None:
            try:
                task["progress"] = float(task["progress"])
            except (TypeError, ValueError):
                fail("progress pitää olla numero väliltä 0...1.")
        if "read" in task and not isinstance(task["read"], bool):
            fail("read pitää olla true tai false.")
    for approval in approvals:
        if not isinstance(approval, dict):
            fail("Hyväksyntä ei ole objekti.")
        require_text(approval.get("id"), "Hyväksynnältä puuttuu id.")
        require_text(approval.get("title"), "Hyväksynnältä puuttuu otsikko.")
        require_text(approval.get("agent"), "Hyväksynnältä puuttuu agentti.")
        approval["status"] = canonical_status(approval.get("status"), APPROVAL_STATUS, "hyväksyntä")
    cleaned_notices = []
    for notice in notices:
        if not isinstance(notice, dict):
            fail("Ilmoitus ei ole objekti.")
        require_text(notice.get("id"), "Ilmoitukselta puuttuu id.")
        require_text(notice.get("text"), "Ilmoitukselta puuttuu teksti.")
        level = notice.get("level", "info")
        notice["level"] = NOTICE_LEVEL.get(str(level).strip().lower(), "info")
        cleaned_notices.append(notice)
    doc["tasks"] = tasks
    doc["approvals"] = approvals
    doc["notices"] = cleaned_notices
    doc.pop("notifications", None)
    return doc


def load(path: Path) -> dict:
    if not path.exists():
        return fresh()
    try:
        doc = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        fail(f"JSON ei ole kelvollinen: {error}")
    return normalize(doc)


def save(path: Path, doc: dict) -> None:
    doc["updatedAt"] = now_iso()
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(doc, ensure_ascii=False, indent=2) + "\n"
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(payload, encoding="utf-8")
    temporary.replace(path)
    print(f"Päivitettiin {path}", file=sys.stderr)


def find(items: list, item_id: str) -> dict | None:
    for item in items:
        if item.get("id") == item_id:
            return item
    return None


def upsert_task(doc: dict, item_id: str, title: str | None, agent: str | None) -> dict:
    task = find(doc["tasks"], item_id)
    if task is None:
        if not title or not agent:
            fail("Uusi tehtävä tarvitsee --title ja --agent.")
        task = {"id": item_id, "title": title, "agent": agent, "status": "running", "read": False}
        doc["tasks"].append(task)
    if title:
        task["title"] = title
    if agent:
        task["agent"] = agent
    return task


def command_put(path: Path, source: str) -> None:
    raw = sys.stdin.read() if source == "-" else Path(source).read_text(encoding="utf-8")
    try:
        doc = json.loads(raw)
    except json.JSONDecodeError as error:
        fail(f"JSON ei ole kelvollinen: {error}")
    save(path, normalize(doc))


def command_running(path: Path, args: argparse.Namespace) -> None:
    doc = load(path)
    task = upsert_task(doc, args.id, args.title, args.agent)
    task["status"] = "running"
    task["startedAt"] = task.get("startedAt") or now_iso()
    task.pop("finishedAt", None)
    if args.progress is not None:
        task["progress"] = args.progress
    if args.url:
        task["url"] = args.url
    save(path, doc)


def command_finish(path: Path, args: argparse.Namespace, status: str) -> None:
    doc = load(path)
    task = upsert_task(doc, args.id, args.title, args.agent)
    task["status"] = status
    task["finishedAt"] = now_iso()
    task["read"] = False
    if status == "completed":
        task["progress"] = 1
    if args.summary:
        task["summary"] = args.summary
    if args.url:
        task["url"] = args.url
    save(path, doc)


def command_approval(path: Path, args: argparse.Namespace) -> None:
    doc = load(path)
    item = find(doc["approvals"], args.id)
    if item is None:
        if not args.title or not args.agent:
            fail("Uusi hyväksyntä tarvitsee --title ja --agent.")
        item = {
            "id": args.id,
            "title": args.title,
            "agent": args.agent,
            "status": "pending",
        }
        doc["approvals"].append(item)
    if args.title:
        item["title"] = args.title
    if args.agent:
        item["agent"] = args.agent
    item["status"] = "pending"
    item["requestedAt"] = item.get("requestedAt") or now_iso()
    if args.detail:
        item["detail"] = args.detail
    if args.action_url:
        item["actionUrl"] = args.action_url
    if args.open_url:
        item["openUrl"] = args.open_url
    save(path, doc)


def command_decide(path: Path, args: argparse.Namespace) -> None:
    doc = load(path)
    item = find(doc["approvals"], args.id)
    if item is None:
        fail(f"Hyväksyntää ei löydy: {args.id}")
    item["status"] = args.decision
    save(path, doc)


def command_read(path: Path, args: argparse.Namespace) -> None:
    doc = load(path)
    task = find(doc["tasks"], args.id)
    if task is None:
        fail(f"Tehtävää ei löydy: {args.id}")
    task["read"] = True
    save(path, doc)


def command_notice(path: Path, args: argparse.Namespace) -> None:
    doc = load(path)
    notice_id = args.id or f"notice-{int(time.time())}"
    level = NOTICE_LEVEL.get(args.level.strip().lower(), "info")
    existing = find(doc["notices"], notice_id)
    payload = {"id": notice_id, "text": args.text, "level": level}
    if existing is None:
        doc["notices"].append(payload)
    else:
        existing.update(payload)
    save(path, doc)


def command_show(path: Path) -> None:
    doc = load(path) if path.exists() else fresh()
    json.dump(doc, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")


def extract_dir(argv: list[str]) -> tuple[Path, list[str]]:
    directory = Path.home() / ".agent-island"
    rest: list[str] = []
    index = 0
    while index < len(argv):
        if argv[index] == "--dir":
            if index + 1 >= len(argv):
                fail("--dir tarvitsee polun.")
            directory = Path(argv[index + 1]).expanduser()
            index += 2
            continue
        rest.append(argv[index])
        index += 1
    return directory, rest


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="push-status.sh",
        description="Päivitä Leap Islandin tilatiedosto yhdellä komennolla.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    put = sub.add_parser("put", help="Korvaa tila JSON-tiedostolla tai stdinillä (-).")
    put.add_argument("file")

    show = sub.add_parser("show", help="Tulosta nykyinen tila.")
    del show

    running = sub.add_parser("running", help="Merkitse tehtävä käynnissä olevaksi.")
    running.add_argument("--id", required=True)
    running.add_argument("--title")
    running.add_argument("--agent")
    running.add_argument("--progress", type=float)
    running.add_argument("--url")

    for name in ("complete", "fail"):
        finish = sub.add_parser(name, help="Merkitse tehtävä valmiiksi tai epäonnistuneeksi.")
        finish.add_argument("--id", required=True)
        finish.add_argument("--title")
        finish.add_argument("--agent")
        finish.add_argument("--summary")
        finish.add_argument("--url")

    approval = sub.add_parser("approval", help="Lisää tai päivitä odottava hyväksyntä.")
    approval.add_argument("--id", required=True)
    approval.add_argument("--title")
    approval.add_argument("--agent")
    approval.add_argument("--detail")
    approval.add_argument("--action-url")
    approval.add_argument("--open-url")

    decide = sub.add_parser("decide", help="Kirjaa hyväksyntä tai hylkäys.")
    decide.add_argument("--id", required=True)
    decide.add_argument("--decision", required=True, choices=("approved", "rejected"))

    mark = sub.add_parser("read", help="Kuittaa tehtävä luetuksi.")
    mark.add_argument("--id", required=True)

    notice = sub.add_parser("notice", help="Lisää toast-ilmoitus.")
    notice.add_argument("--text", required=True)
    notice.add_argument("--id")
    notice.add_argument("--level", default="info")
    return parser


def main(argv: list[str] | None = None) -> None:
    incoming = list(sys.argv[1:] if argv is None else argv)
    directory, rest = extract_dir(incoming)
    if rest and rest[0] not in {
        "put", "show", "running", "complete", "fail", "approval", "decide", "read", "notice", "-h", "--help"
    } and not rest[0].startswith("-"):
        rest = ["put", *rest]
    args = build_parser().parse_args(rest)
    path = directory / "state.json"
    if args.command == "put":
        command_put(path, args.file)
    elif args.command == "show":
        command_show(path)
    elif args.command == "running":
        command_running(path, args)
    elif args.command == "complete":
        command_finish(path, args, "completed")
    elif args.command == "fail":
        command_finish(path, args, "failed")
    elif args.command == "approval":
        command_approval(path, args)
    elif args.command == "decide":
        command_decide(path, args)
    elif args.command == "read":
        command_read(path, args)
    elif args.command == "notice":
        command_notice(path, args)


if __name__ == "__main__":
    main()
