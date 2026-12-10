"""Review the messages users reported as scams, and manage what PhishGuard has learned.

    python -m phishguard_server.review                  # go through the reports, one by one
    python -m phishguard_server.review --list           # list the reports waiting for review
    python -m phishguard_server.review --approve ID     # approve a report without the prompt
    python -m phishguard_server.review --reject ID
    python -m phishguard_server.review --add-text "..." # add a scam text you checked yourself
    python -m phishguard_server.review --import set.jsonl   # add the "scam" lines of a set
    python -m phishguard_server.review --add-link evil-site.top
    python -m phishguard_server.review --summary        # how much has been learned

Approved texts go to the known_texts collection: new messages that are the same, or almost,
are flagged at once. They also become training examples for the decision model.
Rejected reports are remembered, so they are never shown again.
It uses the same database as the server (Firestore when FIREBASE_SERVICE_ACCOUNT is set).
"""

import argparse
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from .analysis.community import MIN_WORDS, link_key, text_id, text_tokens
from .config import Settings
from .dataset import add_examples, make_example
from .storage import Stores


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def pending(stores: Stores) -> list[dict[str, Any]]:
    """Reports not reviewed yet, one per text, oldest first."""
    reviewed = {r.get("id") for r in stores.scam_reviews.all()}
    known = {r.get("id") for r in stores.known_texts.all()}
    waiting: dict[str, dict[str, Any]] = {}
    for c in sorted(stores.scam_candidates.all(), key=lambda c: str(c.get("receivedAt", ""))):
        text = c.get("maskedText") or ""
        id_ = c.get("id") or text_id(text)
        if text and id_ not in reviewed and id_ not in known and id_ not in waiting:
            waiting[id_] = {**c, "id": id_}
    return list(waiting.values())


def add_text(stores: Stores, text: str, origin: str) -> str | None:
    """Adds an approved scam text. None when it is too short to be compared."""
    if len(text_tokens(text)) < MIN_WORDS:
        return None
    id_ = text_id(text)
    if id_ not in {r.get("id") for r in stores.known_texts.all()}:
        stores.known_texts.append({"id": id_, "text": text, "origin": origin, "addedAt": _now()})
    return id_


def decide(stores: Stores, candidate: dict[str, Any], approve: bool) -> str:
    id_ = candidate["id"]
    if approve and add_text(stores, candidate["maskedText"], "user report") is None:
        approve = False  # Too short: nothing could be matched with it.
    decision = "approved" if approve else "rejected"
    if approve:
        # An approved report is also a labelled example for the next training of the model.
        add_examples(
            stores, [make_example(candidate["maskedText"], "scam", "user report", "team review")]
        )
    stores.scam_reviews.append({"id": id_, "decision": decision, "reviewedAt": _now()})
    return decision


def add_link(stores: Stores, link: str) -> str:
    key = link_key(link)
    if key not in {r.get("key") for r in stores.known_links.all()}:
        stores.known_links.append(
            {"id": text_id(key), "key": key, "source": "PhishGuard team", "addedAt": _now()}
        )
    return key


def import_set(stores: Stores, path: Path) -> int:
    added = 0
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        item = json.loads(line)
        if item.get("label") == "scam" and add_text(stores, item["text"], f"import {path.name}"):
            added += 1
    return added


def _interactive(stores: Stores) -> None:
    items = pending(stores)
    if not items:
        print("No report waiting for review.")
        return
    print(f"{len(items)} report(s) to review. a = approve (it is a scam), r = reject, "
          "s = skip, q = quit.\n")  # fmt: skip
    for n, c in enumerate(items, 1):
        print(f"--- {n}/{len(items)}  id {c['id']}  received {str(c.get('receivedAt'))[:16]}")
        print(c["maskedText"])
        answer = ""
        while answer not in {"a", "r", "s", "q"}:
            answer = input("[a/r/s/q] > ").strip().lower()[:1]
        if answer == "q":
            return
        if answer in {"a", "r"}:
            print("->", decide(stores, c, approve=answer == "a"), "\n")


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--list", action="store_true")
    group.add_argument("--approve", metavar="ID")
    group.add_argument("--reject", metavar="ID")
    group.add_argument("--add-text", metavar="TEXT")
    group.add_argument("--import", dest="import_set", metavar="FILE", type=Path)
    group.add_argument("--add-link", metavar="LINK")
    group.add_argument("--summary", action="store_true")
    args = parser.parse_args(argv)

    settings = Settings.load()
    stores = Stores.from_settings(settings.data_dir, settings.firebase_service_account)
    print(f"Database: {stores.backend}", file=sys.stderr)

    if args.list:
        for c in pending(stores):
            print(f"{c['id']}  {c['maskedText'][:100]!r}")
    elif args.approve or args.reject:
        wanted = args.approve or args.reject
        match = next((c for c in pending(stores) if c["id"] == wanted), None)
        if match is None:
            sys.exit(f"No pending report with id {wanted}")
        print(decide(stores, match, approve=bool(args.approve)))
    elif args.add_text:
        id_ = add_text(stores, args.add_text, "team")
        print(f"Added ({id_})" if id_ else f"Too short: at least {MIN_WORDS} words are needed")
    elif args.import_set:
        print(f"{import_set(stores, args.import_set)} scam text(s) added")
    elif args.add_link:
        print(f"Added: {add_link(stores, args.add_link)}")
    elif args.summary:
        print(
            f"Known scam texts: {len(stores.known_texts.all())}\n"
            f"Known scam links: {len(stores.known_links.all())}\n"
            f"Reports waiting for review: {len(pending(stores))}"
        )
    else:
        _interactive(stores)


if __name__ == "__main__":
    main()
