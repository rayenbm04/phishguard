---
title: PhishGuard decision model
sdk: docker
app_port: 7860
pinned: false
---

# PhishGuard decision model (Hugging Face Space)

API used by the PhishGuard server to ask the fine-tuned decision model whether a message is a
scam. Copy the four files of this folder (`README.md`, `Dockerfile`, `requirements.txt`,
`app.py`) into a new Space (SDK **Docker**, hardware **CPU basic**, free).

Variables and secrets of the Space:

| Name | Kind | Value |
| --- | --- | --- |
| `MODEL_ID` | variable | the model uploaded by `training/finetune_decision.py --push` |
| `MODEL_REVISION` | variable (optional) | a commit of that model, to pin a version |
| `API_TOKEN` | secret | a long random string; the PhishGuard server sends it (`DECISION_MODEL_TOKEN`) |
| `HF_TOKEN` | secret (optional) | only if the model repository is private |

Endpoints: `GET /health` and `POST /predict` with `{"text": "..."}`, answering
`{"scam_probability": 0.97, "model_version": "v20261210-1200"}`.

A free Space sleeps when nobody uses it: the PhishGuard server then waits at most
`decision_timeout` (4 s) and lets its fixed rules decide alone.
