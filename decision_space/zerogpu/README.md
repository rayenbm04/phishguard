# Decision model on a free Hugging Face ZeroGPU Space

On the free Hugging Face tier, Gradio Spaces run on **ZeroGPU**: a GPU is attached only while
a function decorated with `@spaces.GPU` runs. This folder is the ZeroGPU version of the decision
model service. No bank card is needed.

The PhishGuard server calls it through the Gradio API with a Hugging Face token
(`DECISION_MODEL_API=gradio`), so the GPU time counts against that account's free daily quota.
Getting a GPU takes a few seconds, so the server waits longer for this model (`DECISION_TIMEOUT`)
and adds that time to its budget, so the explanation still has its share.

## Create the Space

1. huggingface.co → **New → Space**: SDK **Gradio**, template **Blank**, hardware **ZeroGPU (Free)**.
2. **Files → Upload files**: `app.py` and `requirements.txt` from this folder. Keep the Space's own
   `README.md`.
3. **Settings → Variables**: `MODEL_ID` = `<hf-user>/phishguard-decision`.
4. When the Space shows **Running**, try a message in its form: the answer is
   `{"scam_probability": ..., "model_version": "..."}`.

## Connect the server

Create a **Read** token (huggingface.co → Settings → Access Tokens), then set in Render →
Environment (and in `server/.env`):

```text
DECISION_MODEL_URL=https://<hf-user>-<space-name>.hf.space
DECISION_MODEL_API=gradio
DECISION_MODEL_TOKEN=hf_...            # the Read token
DECISION_TIMEOUT=15
DECISION_LANGUAGES=en,fr
```

The server log line shows `decision model: on (en,fr)`; every verdict in Firestore records the
model's probability and version (`decisionModel`), and `GET /stats` counts its answers.

## Limits

- The free ZeroGPU quota is limited per day; beyond it, or while the Space wakes up after a long
  idle period, calls time out and PhishGuard's fixed rules decide alone.
- The live usage dashboard of the main service (`../app.py`) is not included here; the Firestore
  trail and `/stats` show the model's use.
