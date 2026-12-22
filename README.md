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

## Getting started

**Server** (Python 3.10+). API keys and options are described in [`server/README.md`](server/README.md).

```powershell
cd server
python -m venv .venv
.venv\Scripts\python -m pip install -e ".[dev]"
copy .env.example .env
.venv\Scripts\python -m uvicorn phishguard_server.main:app --host 0.0.0.0 --reload
```

Interactive API docs: http://127.0.0.1:8000/docs

**App** (Flutter, Android emulator running). The emulator reaches the local server at `10.0.2.2:8000`.

```powershell
cd app
flutter pub get
flutter run
```

On a physical phone on the same network: `flutter run --dart-define=API_URL=http://<PC-IP>:8000`.
A signed APK is attached to every [release](https://github.com/rayenbm04/phishguard/releases).

**Decision LLM** (optional; without it the rules decide alone): see
[`training/README.md`](training/README.md) to train it (Colab or a local NVIDIA GPU) and
[`decision_space/zerogpu`](decision_space/zerogpu/README.md) to serve it for free on a Hugging Face
ZeroGPU Space, as PhishGuard does in production. [`decision_space`](decision_space/README.md) also
runs it on a PC or any Docker host.

## Quality

| Check | Command |
| --- | --- |
| App static analysis and tests (81 test cases) | `cd app; flutter analyze; flutter test` |
| Server tests (108), lint and format | `cd server; pytest -q; ruff check .; ruff format --check .` |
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

The whole project was built together by the four team members.
