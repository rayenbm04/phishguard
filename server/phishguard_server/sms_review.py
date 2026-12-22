"""Turns the SMS of a phone into a review sheet for the training set, on your own PC.

    python -m phishguard_server.sms_review --iphone-backup "<backup folder>" -o review.csv
    (encrypted backup: pip install iphone_backup_decrypt; the password is asked for)
    python -m phishguard_server.sms_review --android-xml sms-20261211.xml -o review.csv

Then open review.csv (Excel, LibreOffice, Google Sheets), fill the "label" column with
scam / legit (anything else, or empty, means "leave out"), delete any name or address left
in a text, save as CSV, and import it:

    python -m phishguard_server.dataset import review.csv --source "team SMS" --by "<name>"

What it does:
- reads received messages only (not the ones you sent);
- keeps by default only messages from services (sender names like "BIAT" or "Ooredoo",
  short codes), not from people: add --include-people to keep those too (ask them first);
- masks card, account, phone and ID numbers, like the app, and removes duplicates;
- adds a "suggestion" column from PhishGuard's own rules (offline), to speed up the review:
  it is only a hint, the label is yours.
Nothing leaves the PC.
"""

import argparse
import asyncio
import csv
import getpass
import logging
import os
import plistlib
import re
import sqlite3
import tempfile
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path

import httpx

from .analysis.community import text_id
from .dataset import FORMULA_STARTS, guess_language, mask
from .evaluate import offline_pipeline
from .models import AnalyseRequest

# The Messages database inside an iPhone backup (its file name is a fixed hash).
IPHONE_SMS_DB = "3d0d7e5fb2ce288813306e4d4636395e047a3d28"
MIN_CHARS = 20
_PERSON = re.compile(r"^\+?[\d\s().-]{7,}$")


@dataclass(frozen=True)
class Sms:
    sender: str
    text: str
    from_person: bool


def is_person(sender: str) -> bool:
    """A phone number (7 digits or more) or an e-mail is a person; a name or short code is not."""
    sender = sender.strip()
    return bool(_PERSON.match(sender)) or "@" in sender


def _attributed_text(blob: bytes | None) -> str | None:
    """Recent iOS versions keep the text in an NSAttributedString blob, not in "text"."""
    if not blob or b"NSString" not in blob:
        return None
    try:
        rest = blob.split(b"NSString", 1)[1][5:]
        if rest[0] == 0x81:
            length, rest = int.from_bytes(rest[1:3], "little"), rest[3:]
        else:
            length, rest = rest[0], rest[1:]
        return rest[:length].decode("utf-8", errors="ignore")
    except (IndexError, ValueError):
        return None


def find_iphone_db(backup: Path) -> Path:
    """The sms.db of an unencrypted iTunes / Apple Devices backup folder."""
    for candidate in (backup / IPHONE_SMS_DB[:2] / IPHONE_SMS_DB, backup / IPHONE_SMS_DB):
        if candidate.is_file():
            return candidate
    found = list(backup.rglob(IPHONE_SMS_DB))
    if not found:
        raise FileNotFoundError(
            f"No Messages database in {backup}. Use an unencrypted backup "
            "(Apple Devices / iTunes: untick 'Encrypt local backup')."
        )
    return found[0]


def is_encrypted(backup: Path) -> bool:
    manifest = backup / "Manifest.plist"
    if not manifest.is_file():
        return False
    with manifest.open("rb") as f:
        return bool(plistlib.load(f).get("IsEncrypted"))


def decrypt_messages_db(backup: Path, password: str, out: Path) -> None:
    """Decrypts only the Messages database of an encrypted backup (iphone_backup_decrypt)."""
    try:
        from iphone_backup_decrypt import EncryptedBackup, RelativePath
    except ImportError as exc:
        raise SystemExit(
            "This backup is encrypted. Install the decryption library first:\n"
            "  .venv\\Scripts\\python -m pip install iphone_backup_decrypt"
        ) from exc
    try:
        EncryptedBackup(backup_directory=str(backup), passphrase=password).extract_file(
            relative_path=RelativePath.TEXT_MESSAGES, output_filename=str(out)
        )
    except Exception as exc:  # The library raises several kinds of errors.
        raise SystemExit(f"Could not decrypt the backup (wrong password?): {exc}") from exc


def read_iphone(backup: Path, password: str | None = None) -> list[Sms]:
    if not is_encrypted(backup):
        return _read_messages_db(find_iphone_db(backup))
    if not password:
        raise SystemExit("This backup is encrypted: its password is needed.")
    # The decrypted copy lives only in a temporary folder, deleted right after reading.
    with tempfile.TemporaryDirectory() as folder:
        plain = Path(folder) / "sms.db"
        decrypt_messages_db(backup, password, plain)
        return _read_messages_db(plain)


def _read_messages_db(path: Path) -> list[Sms]:
    db = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    try:
        rows = db.execute(
            """SELECT m.text, m.attributedBody, COALESCE(h.id, '')
               FROM message m LEFT JOIN handle h ON m.handle_id = h.ROWID
               WHERE m.is_from_me = 0"""
        ).fetchall()
    except sqlite3.DatabaseError as exc:
        raise SystemExit(f"Cannot read the Messages database: {exc} (encrypted backup?)") from exc
    finally:
        db.close()
    out = []
    for text, body, sender in rows:
        text = text or _attributed_text(body)
        if text:
            out.append(Sms(sender, text, is_person(sender)))
    return out


def read_android(xml_file: Path) -> list[Sms]:
    """XML written by the Android app "SMS Backup & Restore" (type 1 = received)."""
    out = []
    for sms in ET.parse(xml_file).getroot().iter("sms"):
        if sms.get("type") != "1" or not sms.get("body"):
            continue
        sender = sms.get("address", "")
        contact = sms.get("contact_name", "")
        person = is_person(sender) or (contact not in ("", "(Unknown)", "null"))
        out.append(Sms(sender, sms.get("body", ""), person))
    return out


async def suggestions(texts: list[str]) -> list[str]:
    """PhishGuard's offline rules on each text: a hint for the review, never the label."""
    logging.getLogger("uvicorn.error").setLevel(logging.ERROR)
    hints = []
    async with httpx.AsyncClient() as http:
        pipeline = offline_pipeline(http)
        for text in texts:
            verdict = await pipeline.run(
                AnalyseRequest.model_validate(
                    {
                        "message": {
                            "text": text,
                            "maskedItems": 0,
                            "language": guess_language(text),
                        },
                        "appVersion": "sms-review",
                    }
                )
            )
            hints.append(
                {"FRAUDULENT": "scam?", "SUSPICIOUS": "scam?", "SAFE": "legit?"}.get(
                    verdict.level.value, "?"
                )
            )
    return hints


def build_rows(messages: list[Sms], include_people: bool) -> list[dict[str, str]]:
    rows, seen = [], set()
    for sms in messages:
        if sms.from_person and not include_people:
            continue
        text = mask(" ".join(sms.text.split()))
        id_ = text_id(text)
        if len(text) < MIN_CHARS or id_ in seen:
            continue
        seen.add(id_)
        rows.append(
            {
                "label": "",
                "suggestion": "",
                "language": guess_language(text),
                # A service's name helps the review; a person's number is never written.
                "sender": "(person)" if sms.from_person else sms.sender,
                "text": text,
            }
        )
    for row, hint in zip(rows, asyncio.run(suggestions([r["text"] for r in rows])), strict=True):
        row["suggestion"] = hint
    return rows


def write_sheet(rows: list[dict[str, str]], out: Path) -> None:
    # utf-8-sig: Excel then shows accents and Arabic correctly.
    with out.open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=["label", "suggestion", "language", "sender", "text"])
        writer.writeheader()
        # A leading apostrophe: Excel shows the text instead of running it as a formula
        # (dataset.read_rows removes it).
        writer.writerows(
            {k: "'" + v if v.startswith(FORMULA_STARTS) else v for k, v in r.items()} for r in rows
        )


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--iphone-backup", type=Path, help="folder of an unencrypted backup")
    source.add_argument("--android-xml", type=Path, help='file from "SMS Backup & Restore"')
    parser.add_argument("-o", "--out", type=Path, default=Path("review.csv"))
    parser.add_argument(
        "--include-people",
        action="store_true",
        help="also keep messages from people (only with their agreement)",
    )
    args = parser.parse_args(argv)

    if args.iphone_backup:
        password = None
        if is_encrypted(args.iphone_backup):
            # Asked without echo, never written anywhere.
            password = os.environ.get("IPHONE_BACKUP_PASSWORD") or getpass.getpass(
                "This backup is encrypted. Backup password: "
            )
        messages = read_iphone(args.iphone_backup, password)
    else:
        messages = read_android(args.android_xml)
    rows = build_rows(messages, args.include_people)
    write_sheet(rows, args.out)
    by_language: dict[str, int] = {}
    for r in rows:
        by_language[r["language"]] = by_language.get(r["language"], 0) + 1
    print(
        f"{len(messages)} received messages read, {len(rows)} to review in {args.out} "
        f"(by language: {by_language}). Fill the 'label' column with scam / legit."
    )


if __name__ == "__main__":
    main()
