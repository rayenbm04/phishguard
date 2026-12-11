# Decision LLM inference service

Small API that serves the fine-tuned PhishGuard decision model
([`../training`](../training/README.md)). The analysis server calls it for every message in an
enabled language. Its home page is a live usage dashboard: every prediction made for the
server appears within 2 seconds, with its probability, latency and the device used.

| Endpoint | Description |
| --- | --- |
| `GET /health` | Model id, model version and device (`cuda` or `cpu`) |
| `POST /predict` | `{"text": "..."}` → `{"scam_probability": 0.97, "model_version": "v20261211-1155"}` |
| `GET /stats` | Calls served (server / test form), average latency, device, last 25 calls |
| `GET /` | Gradio page: **Live usage** dashboard and **Try it** form |

Usage is kept in memory only and resets when the service restarts; the texts it shows are
already masked by the app.

The model is loaded once at startup: in fp16 on an NVIDIA GPU when PyTorch sees one, otherwise
in fp32 on the CPU (about 2 GB of RAM). When `API_TOKEN` is set, `/predict` requires
`Authorization: Bearer <API_TOKEN>`; the PhishGuard server sends it as `DECISION_MODEL_TOKEN`.

## Configuration

| Variable | Description |
| --- | --- |
| `MODEL_ID` | Model on the Hugging Face Hub, as pushed by `finetune_decision.py --push` |
| `MODEL_REVISION` | Optional commit of that model, to pin a version |
| `API_TOKEN` | Shared secret required by `/predict` |
| `HF_TOKEN` | Only if the model repository is private |
| `DEVICE` | `cuda` or `cpu`; by default the GPU when available |
| `HF_HOME` | Where the model is cached (about 1 GB) |

## Run locally (Windows, NVIDIA GPU or CPU)

```powershell
cd decision_space
python -m venv .venv
.venv\Scripts\python -m pip install torch --index-url https://download.pytorch.org/whl/cu128   # GPU; omit the index for CPU only
.venv\Scripts\python -m pip install transformers safetensors gradio

$env:MODEL_ID = "<hf-user>/phishguard-decision"
$env:API_TOKEN = "<long random string>"
.venv\Scripts\python app.py
```

Then set `DECISION_MODEL_URL=http://127.0.0.1:7860` and `DECISION_MODEL_TOKEN` for the server.
Check that `/health` reports `"device": "cuda"` when a GPU is expected.

## Host it

- **Hugging Face ZeroGPU Space (free, no bank card):** used by PhishGuard in production. Use the
  dedicated version in [`zerogpu/`](zerogpu/README.md); the server calls it with
  `DECISION_MODEL_API=gradio`. (CPU Spaces now require a paid plan.)
- **Oracle Cloud Always Free** (2 Arm cores, 12 GB; sign-up needs a bank card): ready-made kit with
  HTTPS and a password-protected dashboard in [`deploy/oracle`](deploy/oracle/README.md).
- **Any Docker host** with about 2 GB of memory: `Dockerfile` in this folder.

When the service is unreachable, asleep or slower than `DECISION_TIMEOUT` (4 s by default), the PhishGuard server lets its fixed
rules decide alone: the model's absence never makes a verdict "safe".
