# PhishGuard decision model (Hugging Face Space)

API used by the PhishGuard server to ask the fine-tuned decision model whether a message is a
scam, with a small test form on its home page.

## Create the Space (free)

1. huggingface.co → **New → Space**: SDK **Gradio**, template **Blank**, hardware **CPU basic**.
2. **Files → Add file → Upload files**: upload `app.py` and `requirements.txt` from this folder.
   Keep the `README.md` that Hugging Face created (its header sets the Gradio version).
3. **Settings → Variables and secrets**:

| Name | Kind | Value |
| --- | --- | --- |
| `MODEL_ID` | variable | the model uploaded by `training/finetune_decision.py --push` |
| `MODEL_REVISION` | variable (optional) | a commit of that model, to pin a version |
| `API_TOKEN` | secret | a long random string; the PhishGuard server sends it (`DECISION_MODEL_TOKEN`) |
| `HF_TOKEN` | secret (optional) | only if the model repository is private |

The first build takes a few minutes (PyTorch). The Space address is
`https://<user>-<space-name>.hf.space`.

Endpoints: `GET /health`, and `POST /predict` with `{"text": "..."}` answering
`{"scam_probability": 0.97, "model_version": "v20261210-1200"}`. The test form on `/` gives
the same probability. `Dockerfile` is only for a host that runs Docker.

A free Space sleeps when nobody uses it: the PhishGuard server then waits at most
`decision_timeout` (4 s) and lets its fixed rules decide alone.
