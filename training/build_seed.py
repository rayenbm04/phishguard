"""Builds server/phishguard_server/data/training_seed.jsonl from public labelled sets.

    git clone https://github.com/wspr-ncsu/sms-phishing raw/ncsu
    git clone https://github.com/justmarkham/pycon-2016-tutorial raw/uci
    git clone https://github.com/Intisar3/spam-rules-ml-dl-llm raw/intisar
    python training/build_seed.py raw server/phishguard_server/data/training_seed.jsonl

Sources (cited in training/README.md):
- NCSU SMS phishing (Nahapetyan et al., IEEE S&P 2024, MIT): smishing confirmed by VirusTotal/APWG.
- UCI SMS Spam Collection (Almeida & Gómez Hidalgo, CC BY 4.0): legitimate SMS ("ham"), and
  only the prize / claim "spam" that are scams (marketing is out of scope).
- Bilingual spam teaching dataset (Al Hinai, CC BY 4.0): Arabic and English, written by hand.
- PhishGuard's own French messages (server/phishguard_server/data/eval_set.jsonl, web_messages).
The texts are masked and de-duplicated later, by `python -m phishguard_server.dataset import`.
"""

import csv
import json
import re
import sys
from pathlib import Path

csv.field_size_limit(10**8)
RAW, OUT = Path(sys.argv[1]), Path(sys.argv[2])
REPO = Path(__file__).resolve().parents[1]
rows: list[dict] = []


def add(text: str, label: str, language: str, source: str) -> None:
    text = re.sub(r"\s+", " ", text.replace(" ", " ")).strip()
    if 20 <= len(text) <= 600 and "�" not in text:
        rows.append({"text": text, "label": label, "language": language, "source": source})


fr_words = re.compile(
    r"\b(votre|vous|veuillez|colis|compte|cliquez|livraison|carte|remboursement|suivant"
    r"|disponible|nouvelle|afin)\b",
    re.IGNORECASE,
)
en_words = re.compile(
    r"\b(your|you|the|please|account|package|delivery|click|verify|has been)\b", re.IGNORECASE
)
other_script = re.compile(r"[Ѐ-ӿ一-鿿؀-ۿ]")

ncsu = "NCSU SMS phishing (IEEE S&P 2024)"
with open(RAW / "ncsu/phishing_messages.csv", encoding="utf-8", errors="replace") as f:
    ncsu_rows = list(csv.reader(f))[1:]
for row in ncsu_rows:
    if len(row) < 4 or other_script.search(row[3]):
        continue
    text = row[3]
    if len(fr_words.findall(text)) >= 2:
        add(text, "scam", "fr", ncsu)
    elif len(en_words.findall(text)) >= 2 and not fr_words.search(text):
        add(text, "scam", "en", ncsu)

uci = "UCI SMS Spam Collection"
for line in (RAW / "uci/data/sms.tsv").read_text(encoding="utf-8", errors="replace").splitlines():
    label, _, text = line.partition("\t")
    if "&lt;" in text:
        continue
    if label == "ham":
        add(text, "legit", "en", uci)
    elif re.search(r"won|winner|prize|claim|urgent|award|selected|cash|£\d", text, re.IGNORECASE):
        add(text, "scam", "en", uci)

intisar = "Bilingual spam teaching dataset (Al Hinai)"
for name in ("messages.csv", "tricky.csv"):
    with open(RAW / "intisar/data" / name, encoding="utf-8") as f:
        intisar_rows = list(csv.DictReader(f))
    for r in intisar_rows:
        if r["label"] == "spam" and r.get("category") in ("promo", "loan"):
            continue  # Marketing, not scams.
        add(r["text"], "scam" if r["label"] == "spam" else "legit", r["lang"], intisar)

for line in (REPO / "server/phishguard_server/data/eval_set.jsonl").read_text("utf-8").splitlines():
    if line.strip():
        r = json.loads(line)
        add(r["text"], r["label"], r["language"], "PhishGuard (written by the team)")

OUT.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows), encoding="utf-8")
print(len(rows), "lines written to", OUT)
