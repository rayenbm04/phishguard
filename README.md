<div align="center">

# PhishGuard

**Scam detection for SMS, chat and e-mail messages: a clear verdict, the evidence behind it, and what to do next.**

Android app (Flutter) · FastAPI analysis service · fine-tuned decision LLM · French, Arabic and English

[![CI](https://github.com/rayenbm04/phishguard/actions/workflows/ci.yml/badge.svg)](https://github.com/rayenbm04/phishguard/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/rayenbm04/phishguard?label=APK)](https://github.com/rayenbm04/phishguard/releases/latest)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.10%2B-3776AB?logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?logo=fastapi&logoColor=white)
![Firestore](https://img.shields.io/badge/Firestore-FFCA28?logo=firebase&logoColor=black)

</div>

---

PhishGuard tells a user, in a few seconds, whether a message is a scam. The user pastes it,
shares it from WhatsApp, SMS or Gmail, selects it in any app, or picks a screenshot. Personal
numbers are masked on the phone, then a server combines link reputation, domain analysis,
text signals, a fine-tuned decision LLM and fixed safety rules. A second LLM explains the
verdict in the user's language, citing only evidence the checks actually found.

Built for the Tunisian context (local brands, French / Arabic / English, right-to-left UI),
with a design that generalises to any market.

## Highlights

- **Hybrid decision engine.** Deterministic safety rules and a fine-tuned LLM decide together:
  the model can make a verdict stricter, never milder, and never overrules hard evidence such
  as a blacklisted link. A failed check never yields "safe".
- **Two LLMs, two jobs.** A small multilingual LLM (Qwen2.5-0.5B + LoRA), fine-tuned on public
  labelled sets and real Tunisian SMS reviewed by the team, decides; a hosted LLM (Groq, `gpt-oss-120b`) only writes the explanation and
  is constrained to cite evidence IDs, so it cannot invent reasons, links or contacts.
- **Explainable by design.** Every verdict carries the rule that decided it, the top reasons
  with their source and timestamp, a 12-point checklist of warning signs, and the exact words
  of the message that triggered them.
- **Privacy first.** Card, account, phone and national ID numbers are masked on the device
  before anything is sent. No user account. Verdict statistics never contain the message; only
  masked texts reviewed by the team enter the training set.
- **Learns under human control.** Links confirmed by Google Safe Browsing or VirusTotal are
  remembered automatically; user-reported scams enter the knowledge base and the training set
  only after team review, which guards against data poisoning. Real SMS from team phones are
  read from a phone backup on the PC, masked, and labelled one by one before training.
- **Auditable model usage.** Every verdict records which rule decided and what the decision
  LLM answered; the model service shows each prediction live on a usage dashboard.
- **Measured, not claimed.** Reproducible offline evaluation, dated online evaluation, and a
  model test split that is fixed by message campaign so near-duplicates cannot leak into it.

## Architecture

```mermaid
flowchart LR
    subgraph Phone["Android app (Flutter)"]
        A[Paste / share / select / screenshot] --> M[On-device masking<br/>and OCR]
    end
    M -->|masked text| API

    subgraph Server["Analysis service (FastAPI)"]
        API["POST /analyse"] --> G[Prompt-injection guard]
        G --> C[Clue extraction]
        C --> P{{In parallel}}
        P --> L[Link reputation<br/>Safe Browsing, VirusTotal]
        P --> D[Domain analysis<br/>RDAP age, look-alikes]
        P --> T[Text signals and<br/>known campaigns]
        P --> DM[Decision LLM<br/>fine-tuned Qwen2.5<br/>HF ZeroGPU Space]
        L & D & T & DM --> R[Safety rules<br/>final level]
        R --> X[Explanation LLM<br/>Groq gpt-oss]
    end

    X -->|verdict, reasons, advice| Phone
    Server <--> F[(Firestore)]
    F -.->|training_examples| TR[Training pipeline<br/>LoRA fine-tuning]
    TR -.->|versioned model| DM
```

| Layer | Responsibility | Key technology |
| --- | --- | --- |
| Mobile app | Input (share, text selection, OCR), on-device masking, history, statistics, accessibility, FR/EN/AR | Flutter, Riverpod, GoRouter, Dio, ML Kit, Material 3 |
| Analysis service | Evidence gathering, rule-based decision, explanation, feedback, statistics | Python, FastAPI, Pydantic v2, httpx (async) |
| Decision LLM | Scam probability from the masked text (English and French) | Qwen2.5-0.5B-Instruct, LoRA (PEFT), Transformers, Hugging Face ZeroGPU Space |
| Explanation LLM | User-facing summary, reasons and advice in the user's language | Groq `gpt-oss-120b` (fallback `gpt-oss-20b`), template fallback |
| Data | Verdict statistics, feedback, reviewed scams, training set, model registry | Cloud Firestore (server-only access) |
| Delivery | Tests, lint, signed APK on every tag, container deployment, model hosting | GitHub Actions, Docker, Render, Hugging Face Hub and Spaces |

## Results

| Evaluation | Data | Precision | Recall | Notes |
| --- | --- | --- | --- | --- |
| Decision LLM `v20261211-1155`, test split | 1,611 real messages never seen in training | 0.975 | 0.980 | 0.8 % false alarms; English 0.991 / 0.988; French 0.977 / 0.977 |
| Full pipeline, online (8 Dec 2026) | 435-message multilingual public benchmark | 0.974 | 0.638 | Rules + external services, before the decision LLM |
| Full pipeline, offline | Same benchmark, no network | 0.977 | 0.179 | Reproducible lower bound |

The model is enabled per language only when its test split shows enough legitimate messages
and a false-alarm rate of 3 % or less. Today that is English and French; Arabic stays on the
rules alone (88 % of scams caught, but 3.9 % false alarms). Details in [`training/README.md`](training/README.md).

## Repository

```text
app/             Flutter Android app (features: analyze, results, history, insights, settings)
server/          FastAPI service: analysis pipeline, storage, review, dataset and SMS-review tools
training/        Dataset builder, LoRA fine-tuning script, Colab notebook
decision_space/  Inference API for the decision LLM (GPU or CPU, Hugging Face Space or local)
contracts/       JSON examples shared by the app and server tests (API contract)
docs/            UML (use cases, classes, sequence diagrams), Firebase and release guides
.github/         CI, APK release workflow, issue and PR templates
```

## Installation

PhishGuard has two parts: the **backend** (analysis server) and the **frontend** (Android app).

- **Just trying the app?** Download the APK from the
  [latest release](https://github.com/rayenbm04/phishguard/releases/latest) and open it on an
  Android phone (allow *Install unknown apps* when asked). It uses the hosted server: nothing
  else to install.
- **Running the project from source?** Get the code, start the backend, then the frontend.
  Commands are for Windows PowerShell.

```powershell
git clone https://github.com/rayenbm04/phishguard.git
cd phishguard
```

### Part 1: Backend (FastAPI server)

**Requirements:** [Python](https://www.python.org/downloads/) 3.10 or later.

**1. Install the dependencies** in a virtual environment, from the repository root:

```powershell
cd server
python -m venv .venv
.venv\Scripts\python -m pip install -e ".[dev]"
```

**2. Create the configuration file** `server/.env`. This command never overwrites an existing one:

```powershell
if (-not (Test-Path .env)) { copy .env.example .env }
```

**3. Fill in the keys** in `server/.env`. The server also starts without them, with reduced results:

| Variable | Where to get it (free) | Without it |
| --- | --- | --- |
| `GOOGLE_SAFE_BROWSING_API_KEY` | Google Cloud Console: enable *Safe Browsing API*, then create an API key | Links cannot be fully checked, so they are never declared safe |
| `VIRUSTOTAL_API_KEY` | virustotal.com: profile, *API Key* | Same |
| `LLM_PROVIDER` and `LLM_API_KEY` | `gemini` (aistudio.google.com) or `groq` (console.groq.com) | Template explanations in English, same verdict |

Firestore and the decision LLM are optional; see [Optional services](#optional-services).

**4. Start the server:**

```powershell
.venv\Scripts\python -m uvicorn phishguard_server.main:app --host 0.0.0.0 --reload
```

**5. Check that it works:** http://127.0.0.1:8000/health must answer `"status": "ok"`.
The interactive API documentation is at http://127.0.0.1:8000/docs.

Leave this terminal open while using the app. More details: [`server/README.md`](server/README.md).

### Part 2: Frontend (Flutter app)

**Requirements:** [Flutter](https://docs.flutter.dev/get-started/install) (CI uses 3.47.9) and
[Android Studio](https://developer.android.com/studio) with the Android SDK, plus an emulator or
an Android phone with USB debugging. `flutter doctor` must show no error for Flutter and the
Android toolchain.

**1. Install the dependencies** in a second terminal, from the repository root:

```powershell
cd app
flutter pub get
```

**2. Run the app** with the backend already started:

- **On the Android emulator** (it reaches the PC's server at `10.0.2.2:8000` by default):

  ```powershell
  flutter run
  ```

- **On a physical phone** on the same Wi-Fi as the PC. Replace `<PC-IP>` with the PC's IPv4 address
  (shown by `ipconfig`), and allow Python through the Windows firewall if asked:

  ```powershell
  flutter run --dart-define=API_URL=http://<PC-IP>:8000
  ```

**3. Build an APK** (optional). A release build needs a server reachable over HTTPS:

```powershell
flutter build apk --release --dart-define=API_URL=https://<server>
```

The file is `app/build/app/outputs/flutter-apk/app-release.apk`. Signing and publishing are covered
in [`docs/RELEASE.md`](docs/RELEASE.md).

### Optional services

| Service | Without it | Guide |
| --- | --- | --- |
| Firestore database | Data is kept in local files under `server/var/` | [`docs/FIREBASE.md`](docs/FIREBASE.md) |
| Decision LLM | The safety rules decide alone | [`decision_space/README.md`](decision_space/README.md) |

## Documentation

| Document | Content |
| --- | --- |
| [`server/README.md`](server/README.md) | Backend: configuration, analysis pipeline, decision rules, API |
| [`training/README.md`](training/README.md) | Decision LLM: dataset, training and evaluation |
| [`decision_space/README.md`](decision_space/README.md) | Decision LLM: inference service, run locally or with Docker |
| [`decision_space/zerogpu/README.md`](decision_space/zerogpu/README.md) | Decision LLM: free hosting on Hugging Face ZeroGPU (used in production) |
| [`decision_space/deploy/oracle/README.md`](decision_space/deploy/oracle/README.md) | Decision LLM: hosting on Oracle Cloud |
| [`contracts/README.md`](contracts/README.md) | JSON contract between the app and the server |
| [`docs/README.md`](docs/README.md) | UML diagrams |
| [`docs/FIREBASE.md`](docs/FIREBASE.md) | Firestore setup |
| [`docs/RELEASE.md`](docs/RELEASE.md) | Server deployment, APK signing and publishing |
| [`CHANGELOG.md`](CHANGELOG.md) | Version history |

## Quality

| Check | Command |
| --- | --- |
| App static analysis and tests (86 test cases) | `cd app; flutter analyze; flutter test` |
| Server tests (156), lint and format | `cd server; pytest -q; ruff check .; ruff format --check .` |
| Detection accuracy on a labelled set | `python -m phishguard_server.evaluate [file] [--online]` |

All external services (Google Safe Browsing, VirusTotal, RDAP, LLMs, decision model) are faked
in the tests. CI runs every check on each pull request; pushing a `v*` tag builds, signs and
publishes the APK.

## Security and privacy

- Personal numbers are masked on the phone; links are kept because they are the main evidence.
- No user account and no Firebase key in the APK. Firestore rules deny every client; only the
  server, with a service account, reads and writes.
- Secrets live in environment variables (`server/.env`, Render), never in Git.
- Messages are passed to the explanation LLM as untrusted data; hidden instructions are
  stripped first and reported as evidence. URLs written by the LLM are removed.
- The explanation can never change the verdict, and every reason must point to real evidence.

## Engineering practices

- GitHub flow: `main` stays releasable; every change goes through a reviewed pull request with CI.
- Conventional Commits, one tag per milestone, changes recorded in [`CHANGELOG.md`](CHANGELOG.md).
- Shared JSON contract tested on both sides, so the app and server cannot drift apart.
- Design documented in UML: use cases, class and sequence diagrams ([`docs/`](docs/README.md)).

## Team

SUP'COM engineering project (INDP2, 2026/2027), supervised by Dr. Maroua Nouioua.

[BEN MIMOUN Rayen](https://github.com/rayenbm04) ·
[BEN TAMARZIZT Mahdi](https://github.com/MahdiTmrzt) ·
[GARMA Nour El Houda](https://github.com/no2025ur) ·
[TOUHAMI Ayoub](https://github.com/Ayoub-Touhami)


