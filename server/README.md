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
if (-not (Test-Path .env)) { copy .env.example .env }   # une seule fois, puis remplir les clés
.venv\Scripts\python -m uvicorn phishguard_server.main:app --host 0.0.0.0 --reload
```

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
| `GOOGLE_SAFE_BROWSING_API_KEY` | Google Cloud Console → activer « Safe Browsing API » → Identifiants → Clé API | le contrôle échoue → verdict au mieux `UNSURE` |
| `VIRUSTOTAL_API_KEY` | virustotal.com → profil → API Key (gratuit, 4 requêtes/min) | idem |
| `LLM_API_KEY` | Gratuit : Gemini (aistudio.google.com → Get API key, `LLM_PROVIDER=gemini`) ou Groq (console.groq.com → API Keys, `LLM_PROVIDER=groq`) | explication en phrases modèles (anglais), verdict identique |

Attention : ne relancez jamais `copy .env.example .env` quand `.env` existe déjà. Sous PowerShell, `copy` écrase le fichier sans prévenir et vos clés sont perdues.

RDAP (âge des domaines) ne demande pas de clé. Les domaines `.tn` n'ont pas de RDAP public.

## Comment le verdict est décidé

`AnalysisPipeline` (dans `phishguard_server/analysis/`) :

1. `InjectionGuard` retire les instructions cachées destinées à l'IA et les garde comme preuve.
2. `ClueExtractor` trouve les liens, montants, numéros, expéditeurs et mots urgents.
3. `KnownScamMatcher` compare avec les campagnes connues (`data/known_scams.json`) et
   `TextHeuristicCheck` cherche les signes dans les mots (code secret demandé, frais à payer,
   menace de blocage, cadeau, « j'ai changé de numéro », urgence).
4. En parallèle (5 s max) :
   - `LinkReputationCheck` : Google Safe Browsing, puis VirusTotal seulement si le lien n'est pas
     listé ; résultats gardés 6 h dans `ReputationCache` ;
   - `DomainCheck` : âge du domaine (RDAP), imitation d'une marque tunisienne, extension risquée,
     lien raccourci, adresse IP.
5. `SafetyRules` décide (jamais l'IA) :
   - lien sur liste noire → `FRAUDULENT` ;
   - imitation d'une marque sur un site neuf ou risqué → `FRAUDULENT` ;
   - sinon le score de risque décide (≥ 70 `FRAUDULENT`, ≥ 35 `SUSPICIOUS`) ;
   - des instructions cachées pour l'IA → au moins `SUSPICIOUS` ;
   - un contrôle `FAILED` ne donne jamais `SAFE` → `UNSURE` ;
   - un message sans lien n'est `SAFE` que s'il ne montre aucun signe et ne demande ni appel
     ni paiement ; sinon `UNSURE`.
6. `LLMExplainer` rédige le résumé, les 3 raisons et les conseils dans la langue du message.
   Il ne peut que reformuler : chaque raison doit citer une preuve, chaque contact vient de
   `OfficialContactDirectory`, les liens écrits par l'IA sont supprimés, le texte du message
   lui est donné comme donnée non fiable. Si l'IA échoue ou dépasse le temps restant (le tout
   tient en 7,3 s), `TemplateExplainer` répond en phrases modèles.

## Tests et style

```powershell
.venv\Scripts\python -m pytest -q
.venv\Scripts\python -m ruff check .
.venv\Scripts\python -m ruff format --check .
```

108 tests. No test calls Google, VirusTotal, RDAP or an LLM: `tests/fakes.py` simulates them
with an `httpx.MockTransport`, including failures, timeouts and malformed answers.

## Deployment

`Dockerfile` builds the service image; [`../render.yaml`](../render.yaml) deploys it on Render
(free tier, secrets set in the dashboard). See [`../docs/RELEASE.md`](../docs/RELEASE.md).
