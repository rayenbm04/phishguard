# PhishGuard analysis service

FastAPI service that turns a masked message into an explained verdict. It gathers evidence
from external services and local checks, asks the fine-tuned decision LLM for a scam
probability, lets fixed safety rules set the final level, and has a second LLM write the
explanation in the user's language.

Python 3.10+ (CI runs 3.12) · FastAPI · Pydantic v2 · httpx (async) · Cloud Firestore

## Run locally

```powershell
cd server
python -m venv .venv
.venv\Scripts\python -m pip install -e ".[dev]"
if (-not (Test-Path .env)) { copy .env.example .env }   # once, then fill in the keys
.venv\Scripts\python -m uvicorn phishguard_server.main:app --host 0.0.0.0 --reload
```

Never run a plain `copy .env.example .env` when `.env` already exists: PowerShell overwrites it
without asking and your keys are lost.

Open http://127.0.0.1:8000/docs to try the endpoints. The startup log line shows which
services are configured (storage backend, API keys, explanation LLM, decision LLM, size of
the learned scam lists).

## Configuration

All settings come from environment variables or `server/.env` (never committed).

| Variable | Purpose | When empty |
| --- | --- | --- |
| `GOOGLE_SAFE_BROWSING_API_KEY` | Link reputation (Google Cloud → Safe Browsing API) | Link check fails → verdict at best `UNSURE` |
| `VIRUSTOTAL_API_KEY` | Second link opinion, asked only when Google does not list the link (free tier: 4 req/min) | Same |
| `LLM_PROVIDER`, `LLM_API_KEY`, `LLM_MODEL` | Explanation LLM: `groq` or `gemini` (free), `anthropic`, `openai` | Template sentences in English; same verdict |
| `FIREBASE_SERVICE_ACCOUNT` | Firestore service account (JSON or base64), see [`../docs/FIREBASE.md`](../docs/FIREBASE.md) | JSON Lines files under `server/var/` |
| `DECISION_MODEL_URL`, `DECISION_MODEL_TOKEN` | Decision LLM endpoint and its bearer token ([`../decision_space`](../decision_space/README.md)) | Fixed rules decide alone |
| `DECISION_LANGUAGES` | Languages the decision LLM is used for (default `en`; production: `en,fr`, as recommended by the training results) | — |
| `DECISION_MODEL_API` | `rest` (our `/predict` service, default) or `gradio` (Hugging Face ZeroGPU Space) | — |
| `DECISION_TIMEOUT` | Seconds to wait for the decision LLM (default 4; about 15 for ZeroGPU) | — |
| `DATA_DIR` | Folder for the file backend | `server/var/` |

Domain age uses public RDAP and needs no key (`.tn` has no public RDAP).

## Analysis pipeline

`AnalysisPipeline` (`phishguard_server/analysis/`), within a 7.3 s budget; the explanation always gets at least 5 s, even after slow checks:

1. **`InjectionGuard`** strips instructions aimed at an AI from the text and keeps them as evidence.
2. **`ClueExtractor`** finds links, phone numbers, amounts, senders and urgency words.
3. **Local checks:** `KnownScamMatcher` (curated Tunisian campaigns), `CommunityIntel`
   (links and texts learned from confirmed scams) and `TextHeuristicCheck` (secret code
   requested, fee to pay, account threat, prize, "new number", pressure).
4. **In parallel** (5 s for links; 4 s for the model, or `DECISION_TIMEOUT`):
   - `LinkReputationCheck`: Google Safe Browsing, then VirusTotal only if needed; 6 h cache,
     failures are never cached;
   - `DomainCheck`: domain age (RDAP), look-alikes of Tunisian brands, risky TLDs,
     shorteners, IP addresses, punycode;
   - `DecisionModelCheck`: scam probability from the fine-tuned decision LLM.
5. **`SafetyRules`** set the level (see below). The explanation LLM never decides.
6. **`LLMExplainer`** writes the summary, the top 3 reasons and the advice in the user's
   language. Each reason must cite an evidence ID, contacts come only from
   `OfficialContactDirectory`, URLs it writes are removed, and the message is passed as
   untrusted data. On failure or timeout, `TemplateExplainer` answers instead.
7. **`IndicatorReport`** builds the 12-sign checklist shown in the app, from evidence only.

### Decision rules

Applied in order; the first that matches sets the level and is returned as `decidedBy`.

| Rule | Level |
| --- | --- |
| A link is blacklisted (Safe Browsing, ≥ 2 VirusTotal engines, or a learned scam link) | `FRAUDULENT` |
| A brand look-alike on a new, risky or IP-address site | `FRAUDULENT` |
| Risk score ≥ 70 / ≥ 35 (sum of evidence weights) | `FRAUDULENT` / `SUSPICIOUS` |
| Hidden instructions for an AI | at least `SUSPICIOUS` |
| A check failed | `UNSURE`, never `SAFE` |
| No link, but warning words or a request to call or pay | `UNSURE` |
| Decision LLM ≥ 85 % / ≥ 50 % (only if stricter than the above) | `FRAUDULENT` / `SUSPICIOUS` (`DECISION_MODEL`) |
| Rules say `SAFE` but the decision LLM is above 15 % | `UNSURE` (`MODEL_NOT_SURE`) |
| Nothing found | `SAFE` |

The decision LLM can make a level stricter, never milder. When it is not configured, asleep,
too slow or not enabled for the language, the rules decide exactly as they did without it.

## API

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/health` | Status, version and storage backend |
| `POST` | `/analyse` | `AnalyseRequest` → `Verdict` (level, risk score, reasons, advice, `decidedBy`, indicators) |
| `POST` | `/feedback` | 1–5 star rating and/or scam report (masked text only with a report) |
| `GET` | `/stats` | Verdicts by level and by deciding rule, decision-model usage (answers, decisions, versions), average rating, helpful rate, scams reported after a `SAFE` verdict |

One client (IP address) may send 30 requests a minute to `/analyse`, `/feedback` and `/stats`;
after that the answer is HTTP 429.

Models are in `phishguard_server/models.py`; the JSON examples shared with the app tests
are in [`../contracts/`](../contracts/README.md).

## Data

Firestore (production) or JSON Lines files (local runs and tests) behind the same
`Store` interface. Only the server has access; Firestore rules deny every client.

| Collection | Content | Never stored |
| --- | --- | --- |
| `verdicts` | id, level, score, date, language, deciding rule, decision-model probability and version | the message |
| `feedback` | rating, comment, scam report flag | the message |
| `scam_candidates` | masked text of reported scams, awaiting review | personal numbers |
| `scam_reviews` | team decision on each report | the message |
| `known_texts` | approved scam texts, compared with new messages | personal numbers |
| `known_links` | sites of scams confirmed by Safe Browsing or VirusTotal | the query string |
| `training_examples` | labelled masked messages with a fixed train/test split | personal numbers |
| `model_versions` | each trained decision model with its data and test results | — |

## Command-line tools

```powershell
# Review user reports: approved texts become known scams and training examples
.venv\Scripts\python -m phishguard_server.review            # interactive (a = scam, r = reject)
.venv\Scripts\python -m phishguard_server.review --summary

# Training set for the decision LLM (see ../training/README.md)
.venv\Scripts\python -m phishguard_server.sms_review --iphone-backup "<folder>" -o review.csv   # or --android-xml
.venv\Scripts\python -m phishguard_server.dataset import phishguard_server/data/training_seed.jsonl
.venv\Scripts\python -m phishguard_server.dataset import review.csv --source "team SMS" --by "<name>"
.venv\Scripts\python -m phishguard_server.dataset import written.csv --train-only       # never in the test split
.venv\Scripts\python -m phishguard_server.dataset export ..\training\data
.venv\Scripts\python -m phishguard_server.dataset register-model metrics.json

# Accuracy on a labelled set: offline (reproducible) or with the real services
.venv\Scripts\python -m phishguard_server.evaluate [file.jsonl] [--online] [--seed other.jsonl]
```

`evaluate` reports precision, recall, F1, coverage (share of answers other than `UNSURE`) and
lists every mistake. `--seed` loads known scam texts from a different file than the one
measured, so the gain of `CommunityIntel` is measured without leakage.

## Tests and style

```powershell
.venv\Scripts\python -m pytest -q
.venv\Scripts\python -m ruff check .
.venv\Scripts\python -m ruff format --check .
```

156 tests. No test calls Google, VirusTotal, RDAP or an LLM: `tests/fakes.py` simulates them
with an `httpx.MockTransport`, including failures, timeouts and malformed answers.

## Deployment

`Dockerfile` builds the service image; [`../render.yaml`](../render.yaml) deploys it on Render
(free tier, secrets set in the dashboard). See [`../docs/RELEASE.md`](../docs/RELEASE.md).
