"""The labelled messages that train the decision model, kept in the database.

    python -m phishguard_server.dataset import data/training_seed.jsonl   # public sets
    python -m phishguard_server.dataset add --label legit --text "..."    # one message
    python -m phishguard_server.dataset summary                           # what is in it
    python -m phishguard_server.dataset export training/data              # train / test files
    python -m phishguard_server.dataset register-model metrics.json       # after training

Each example: masked text, label ("scam" or "legit"), language, source, who validated it and
its split. The split comes from the words of the message (a hash), so it never changes, and all
the copies of one campaign (same words, other codes or names) land on the same side: a message
in "test" is never used for training, even as a near copy, and the test results stay honest.
Nothing enters without a human decision: public labelled sets, or the team (review, add).
"""

import argparse
import csv
import hashlib
import json
import re
import sys
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from .analysis.community import text_id, text_tokens
from .config import Settings
from .storage import Stores

LABELS = ("scam", "legit")
LANGUAGES = ("fr", "ar", "en")
TEST_PERCENT = 20
MIN_WORDS = 3
# Copies of one campaign kept at most: thousands of copies would teach one template only.
MAX_PER_GROUP = 3

# Same masking as the app (app/lib/core/services/personal_data_masker.dart): the model
# must learn on texts that look like the ones it will receive.
_LINK = re.compile(
    r"(?:https?://|www\.)\S+|\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\."
    r"(?:tn|com|net|org|info|xyz|top|online|site|ly|me|io|co)(?:/\S*)?",
    re.IGNORECASE,
)
# A Tunisian number: 55 123 456, 55123456 or in pairs (55 12 34 56).
_NATIONAL = r"[2-9]\d(?:[ .-]?\d{3}[ .-]?\d{3}|([ .-])\d{2}\1\d{2}\1\d{2})(?!\d)"
_DATE = (
    r"(?:(?:0?[1-9]|[12]\d|3[01])[ .-](?:0?[1-9]|1[0-2])[ .-](?:19|20)\d{2}"
    r"|(?:19|20)\d{2}[ .-](?:0?[1-9]|1[0-2])[ .-](?:0?[1-9]|[12]\d|3[01]))(?!\d)"
)
_MASKS = (
    (re.compile(r"(?<![\d\[])(?:TN\d{2}[ -]?)?(?:\d[ -]?){19,29}\d(?!\d)"), "[ACCOUNT]"),
    (re.compile(rf"(?<!\d)(?:\+|00)?216[ .-]?{_NATIONAL}"), "[PHONE]"),
    # Any other country, written with + or 00.
    (re.compile(r"(?:\+|(?<![\d:.,])00)[1-9](?:[ .()-]{0,2}\d){7,14}(?!\d)"), "[PHONE]"),
    (re.compile(r"(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)"), "[CARD]"),
    (re.compile(rf"(?<!\d){_NATIONAL}"), "[PHONE]"),
    # The same 8 digits in any other grouping, unless they are a date.
    (
        re.compile(rf"(?<!\d)(?!{_DATE})[2-9](?:(?: ?\d){{7}}|(?:\.?\d){{7}}|(?:-?\d){{7}})(?!\d)"),
        "[PHONE]",
    ),
    (re.compile(r"(?<!\d)[01]\d{7}(?!\d)"), "[CIN]"),
)
_ARABIC = re.compile(r"[؀-ۿ]")
_FRENCH = re.compile(
    r"[éèêàçù]|\b(?:le|la|les|votre|vous|est|une|des|pour|compte|colis|cliquez)\b",
    re.IGNORECASE,
)


def mask(text: str) -> str:
    """Hides card, account, phone and CIN numbers; links stay as they are."""
    parts, last = [], 0
    for link in _LINK.finditer(text):
        parts += [_mask_plain(text[last : link.start()]), link.group(0)]
        last = link.end()
    parts.append(_mask_plain(text[last:]))
    return "".join(parts)


def _mask_plain(text: str) -> str:
    for pattern, tag in _MASKS:
        text = pattern.sub(tag, text)
    return text


def guess_language(text: str) -> str:
    if len(_ARABIC.findall(text)) >= 3:
        return "ar"
    return "fr" if _FRENCH.search(text) else "en"


def group_of(text: str) -> str:
    """Same value for the copies of one campaign: its first real words, without codes."""
    words = [w for w in text_tokens(text) if w.isalpha() and len(w) >= 3][:10]
    return hashlib.sha256(" ".join(words).encode()).hexdigest()[:16]


def split_of(group: str) -> str:
    """'test' for 20 % of the campaigns, always the same ones."""
    return "test" if int(group[:8], 16) % 100 < TEST_PERCENT else "train"


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def make_example(
    text: str,
    label: str,
    source: str,
    validated_by: str,
    language: str | None = None,
    split: str | None = None,
) -> dict[str, Any] | None:
    """A new example, or None when the text is too short or the label unknown.

    split="train" forces the training side: for machine-made texts (translations), so the
    test split only ever holds real messages."""
    text = mask(" ".join(text.split()))
    if label not in LABELS or len(text.split()) < MIN_WORDS:
        return None
    group = group_of(text)
    return {
        "id": text_id(text),
        "group": group,
        "text": text,
        "label": label,
        "language": language if language in LANGUAGES else guess_language(text),
        "source": source,
        "validatedBy": validated_by,
        "split": split if split in ("train", "test") else split_of(group),
        "addedAt": _now(),
    }


def add_examples(stores: Stores, examples: list[dict[str, Any] | None]) -> int:
    """Saves the examples not already there (same words = same example), at most
    MAX_PER_GROUP copies of one campaign. Returns how many were added."""
    existing = stores.training_examples.all()
    known = {e.get("id") for e in existing}
    per_group = Counter(e.get("group") for e in existing)
    added = 0
    for example in examples:
        if example is None or example["id"] in known:
            continue
        if per_group[example["group"]] >= MAX_PER_GROUP:
            continue
        stores.training_examples.append(example)
        known.add(example["id"])
        per_group[example["group"]] += 1
        added += 1
    return added


FORMULA_STARTS = ("=", "+", "-", "@")


def _cell(value: str | None) -> str:
    """A cell without the apostrophe sms_review.write_sheet adds before a formula sign."""
    value = (value or "").strip()
    return value[1:] if value.startswith("'") and value[1:].startswith(FORMULA_STARTS) else value


def read_rows(path: Path) -> list[dict[str, str]]:
    """JSON Lines, or a CSV with at least the columns "text" and "label" (a reviewed sheet).
    Rows whose label is not "scam" or "legit" (empty, "skip"...) are left out."""
    if path.suffix.lower() == ".csv":
        with path.open(encoding="utf-8-sig", newline="") as f:
            return [{k.strip(): _cell(v) for k, v in r.items() if k} for r in csv.DictReader(f)]
    return [
        json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()
    ]


def import_file(
    stores: Stores,
    path: Path,
    source: str | None,
    validated_by: str,
    split: str | None = None,
) -> int:
    examples = [
        make_example(
            item.get("text", ""),
            item.get("label", "").lower(),
            source or item.get("source") or path.name,
            validated_by,
            item.get("language") or None,
            split,
        )
        for item in read_rows(path)
    ]
    return add_examples(stores, examples)


def counts(examples: list[dict[str, Any]]) -> dict[str, Any]:
    return {
        "total": len(examples),
        "bySplit": dict(Counter(e["split"] for e in examples)),
        "byLabel": dict(Counter(e["label"] for e in examples)),
        "byLanguageAndLabel": dict(
            sorted(Counter(f"{e['language']}/{e['label']}" for e in examples).items())
        ),
    }


def export(stores: Stores, out_dir: Path) -> dict[str, Any]:
    """Writes train.jsonl, test.jsonl and dataset_info.json (what the model was trained on)."""
    examples = sorted(stores.training_examples.all(), key=lambda e: e["id"])
    out_dir.mkdir(parents=True, exist_ok=True)
    for split in ("train", "test"):
        rows = [
            {"text": e["text"], "label": e["label"], "language": e["language"]}
            for e in examples
            if e["split"] == split
        ]
        lines = "".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows)
        (out_dir / f"{split}.jsonl").write_text(lines, encoding="utf-8")
    ids = "".join(e["id"] for e in examples)
    info = {
        "exportedAt": _now(),
        # Identifies this exact set of examples: kept with the model trained on it.
        "datasetHash": hashlib.sha256(ids.encode()).hexdigest()[:16],
        **counts(examples),
    }
    (out_dir / "dataset_info.json").write_text(json.dumps(info, indent=2), encoding="utf-8")
    return info


def register_model(stores: Stores, metrics_path: Path) -> dict[str, Any]:
    """Records a trained model (metrics.json written by training/finetune_decision.py)."""
    metrics = json.loads(metrics_path.read_text(encoding="utf-8"))
    record = {"id": metrics["version"], **metrics, "registeredAt": _now()}
    stores.model_versions.append(record)
    return record


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    p_import = sub.add_parser("import", help="add a labelled JSON Lines or reviewed CSV file")
    p_import.add_argument("file", type=Path)
    p_import.add_argument("--source", help="where the messages come from")
    p_import.add_argument("--by", default="public labelled set", help="who validated them")
    p_import.add_argument(
        "--train-only",
        action="store_true",
        help="machine-made texts (translations): never put them in the test split",
    )
    p_add = sub.add_parser("add", help="add one message you checked yourself")
    p_add.add_argument("--text", required=True)
    p_add.add_argument("--label", required=True, choices=LABELS)
    p_add.add_argument("--language", choices=LANGUAGES)
    p_add.add_argument("--by", default="team")
    sub.add_parser("summary", help="how many examples, by split, label and language")
    p_export = sub.add_parser("export", help="write train.jsonl and test.jsonl")
    p_export.add_argument("out_dir", type=Path)
    p_register = sub.add_parser("register-model", help="record a trained model's results")
    p_register.add_argument("metrics", type=Path)
    args = parser.parse_args(argv)

    settings = Settings.load()
    stores = Stores.from_settings(settings.data_dir, settings.firebase_service_account)
    print(f"Database: {stores.backend}", file=sys.stderr)

    if args.command == "import":
        split = "train" if args.train_only else None
        print(f"{import_file(stores, args.file, args.source, args.by, split)} example(s) added")
    elif args.command == "add":
        example = make_example(args.text, args.label, "team", args.by, args.language)
        if example is None:
            sys.exit(f"Too short: at least {MIN_WORDS} words are needed")
        added = add_examples(stores, [example])
        print(f"Added ({example['id']}, {example['split']})" if added else "Already there")
    elif args.command == "summary":
        print(json.dumps(counts(stores.training_examples.all()), indent=2))
    elif args.command == "export":
        print(json.dumps(export(stores, args.out_dir), indent=2))
    elif args.command == "register-model":
        record = register_model(stores, args.metrics)
        print(f"Model {record['version']} recorded")


if __name__ == "__main__":
    main()
