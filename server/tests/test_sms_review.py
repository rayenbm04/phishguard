"""SMS of a phone to a review sheet, then to the training set (all on the PC)."""

import csv
import sqlite3

from phishguard_server import dataset, sms_review

BANK = "BIAT: Votre carte 4111 1111 1111 1111 a été débitée de 45,200 DT le 10/12."
SCAM = "Votre colis est bloqué. Payez 2,500 DT de frais sous 24 h : https://poste-tn.top/pay"
FRIEND = "Salut, on se voit demain à 18h au café avec les autres ?"


def iphone_backup(tmp_path):
    folder = tmp_path / "backup" / sms_review.IPHONE_SMS_DB[:2]
    folder.mkdir(parents=True)
    db = sqlite3.connect(folder / sms_review.IPHONE_SMS_DB)
    db.execute("CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT)")
    db.execute(
        "CREATE TABLE message (ROWID INTEGER PRIMARY KEY, text TEXT, attributedBody BLOB, "
        "handle_id INTEGER, is_from_me INTEGER)"
    )
    db.executemany(
        "INSERT INTO handle VALUES (?, ?)", [(1, "BIAT"), (2, "+21698123456"), (3, "85001")]
    )
    blob = (
        b"\x04\x0bstreamtyped\x81\xe8\x03\x84\x01@\x84\x84\x84\x12NSAttributedString\x00\x84\x84\x08NSObject\x00\x85\x92\x84\x84\x84\x08NSString\x01\x94\x84\x01+"
        + bytes([len(SCAM.encode())])
        + SCAM.encode()
    )
    db.executemany(
        "INSERT INTO message (text, attributedBody, handle_id, is_from_me) VALUES (?, ?, ?, ?)",
        [
            (BANK, None, 1, 0),
            (BANK, None, 1, 0),  # Same message twice.
            (FRIEND, None, 2, 0),
            (None, blob, 3, 0),  # Text only in attributedBody (recent iOS).
            ("Message que j'ai envoyé moi-même, à ignorer", None, 1, 1),
        ],
    )
    db.commit()
    db.close()
    return tmp_path / "backup"


def test_iphone_backup_to_review_sheet(tmp_path):
    messages = sms_review.read_iphone(iphone_backup(tmp_path))
    assert len(messages) == 4  # Received only.
    rows = sms_review.build_rows(messages, include_people=False)
    texts = [r["text"] for r in rows]
    assert len(rows) == 2  # Duplicate and person left out.
    assert "[CARD]" in texts[0] and "4111" not in texts[0]
    assert texts[1] == SCAM
    assert rows[1]["suggestion"] == "scam?" and rows[0]["label"] == ""
    assert [r["sender"] for r in rows] == ["BIAT", "85001"]
    assert "(person)" in [r["sender"] for r in sms_review.build_rows(messages, True)]
    assert len(sms_review.build_rows(messages, include_people=True)) == 3


def test_android_export(tmp_path):
    xml = tmp_path / "sms.xml"
    xml.write_text(
        f"""<?xml version="1.0" encoding="UTF-8"?>
<smses count="3">
  <sms address="Ooredoo" body="{BANK}" type="1" contact_name="(Unknown)" />
  <sms address="22333444" body="{FRIEND}" type="1" contact_name="Ali" />
  <sms address="Ooredoo" body="Envoyé par moi, à ignorer complètement" type="2" />
</smses>""",
        encoding="utf-8",
    )
    messages = sms_review.read_android(xml)
    assert [m.from_person for m in messages] == [False, True]


def test_reviewed_sheet_is_imported(stores, tmp_path):
    rows = sms_review.build_rows(sms_review.read_iphone(iphone_backup(tmp_path)), True)
    rows[0]["label"], rows[1]["label"], rows[2]["label"] = "legit", "SCAM", "skip"
    sheet = tmp_path / "review.csv"
    sms_review.write_sheet(rows, sheet)
    assert dataset.import_file(stores, sheet, "team SMS", "Rayen") == 2
    labels = sorted(e["label"] for e in stores.training_examples.all())
    assert labels == ["legit", "scam"]


def test_translations_never_enter_the_test_split(stores, tmp_path):
    path = tmp_path / "translated.csv"
    with path.open("w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(["text", "label", "language"])
        for i in range(30):
            w.writerow(
                [
                    f"Message traduit numéro {chr(65 + i % 26)}{i} pour la réunion de demain",
                    "legit",
                    "fr",
                ]
            )
    dataset.import_file(stores, path, "translated", "Groq", split="train")
    assert {e["split"] for e in stores.training_examples.all()} == {"train"}


def test_people_and_services_are_told_apart():
    assert sms_review.is_person("+216 98 123 456")
    assert sms_review.is_person("98123456")
    assert not sms_review.is_person("BIAT")
    assert not sms_review.is_person("85001")


def test_encrypted_backup_is_decrypted_with_its_password(tmp_path, monkeypatch):
    import plistlib
    import shutil
    import sys
    import types

    plain_backup = iphone_backup(tmp_path)
    plain_db = plain_backup / sms_review.IPHONE_SMS_DB[:2] / sms_review.IPHONE_SMS_DB
    encrypted = tmp_path / "encrypted"
    encrypted.mkdir()
    with (encrypted / "Manifest.plist").open("wb") as f:
        plistlib.dump({"IsEncrypted": True}, f)

    class FakeBackup:  # Stands for iphone_backup_decrypt.EncryptedBackup.
        def __init__(self, *, backup_directory, passphrase):
            if passphrase != "right":
                raise ValueError("bad passphrase")

        def extract_file(self, *, relative_path, output_filename):
            assert relative_path == "Library/SMS/sms.db"
            shutil.copy(plain_db, output_filename)

    fake = types.SimpleNamespace(
        EncryptedBackup=FakeBackup,
        RelativePath=types.SimpleNamespace(TEXT_MESSAGES="Library/SMS/sms.db"),
    )
    monkeypatch.setitem(sys.modules, "iphone_backup_decrypt", fake)

    assert sms_review.is_encrypted(encrypted)
    assert len(sms_review.read_iphone(encrypted, "right")) == 4
    for password in ("wrong", None):
        try:
            sms_review.read_iphone(encrypted, password)
        except SystemExit:
            pass
        else:
            raise AssertionError("an encrypted backup needs the right password")


def test_a_message_never_runs_as_a_formula(tmp_path):
    text = '=HYPERLINK("http://evil.top","Open")'
    row = {"label": "", "suggestion": "?", "language": "en", "sender": "+21671000000", "text": text}
    sheet = tmp_path / "review.csv"
    sms_review.write_sheet([row], sheet)
    with sheet.open(encoding="utf-8-sig", newline="") as f:
        cells = next(csv.DictReader(f))
    assert cells["text"] == "'" + text and cells["sender"] == "'+21671000000"
    assert dataset.read_rows(sheet)[0]["text"] == text  # Removed again on import.
