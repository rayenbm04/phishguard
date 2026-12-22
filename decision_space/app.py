"""PhishGuard decision model API, with a live usage dashboard.

POST /predict {"text": "..."} -> {"scam_probability": 0.97, "model_version": "v20261210-1200"}
GET  /stats   -> calls served, latency, device and the last calls
GET  /        -> Gradio page: "Try it" form and "Live usage" dashboard (refreshed every 2 s)

Runs locally ("python app.py", NVIDIA GPU or CPU) or as a Hugging Face Space (Gradio SDK).

Settings (environment variables, or Space > Settings > Variables and secrets):
- MODEL_ID: the fine-tuned model on the Hub (training/finetune_decision.py --push ...).
- MODEL_REVISION: optional, a commit or tag of that repo, to pin a version.
- API_TOKEN (secret): when set, callers must send "Authorization: Bearer <API_TOKEN>";
  the PhishGuard server sends DECISION_MODEL_TOKEN.
- HF_TOKEN (secret): only if the model repo is private.
- DEVICE: "cuda" or "cpu"; by default the NVIDIA GPU when PyTorch sees one, else the CPU.
"""

import os
import secrets
import threading
import time
from collections import deque
from contextlib import asynccontextmanager
from datetime import datetime

import gradio as gr
import torch
import uvicorn
from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, Field
from transformers import AutoModelForSequenceClassification, AutoTokenizer

MODEL_ID = os.environ.get("MODEL_ID", "rayenbm04/phishguard-decision")
MODEL_REVISION = os.environ.get("MODEL_REVISION") or None
API_TOKEN = os.environ.get("API_TOKEN", "")
MAX_LENGTH = 256
DEVICE = os.environ.get("DEVICE") or ("cuda" if torch.cuda.is_available() else "cpu")
state: dict = {}


class Usage:
    """Calls served since startup, in memory only. Never the texts: this page is public."""

    def __init__(self, keep: int = 25) -> None:
        self.lock = threading.Lock()
        self.started = datetime.now()
        self.calls = {"api": 0, "form": 0}
        self.total_ms = 0.0
        self.last: deque = deque(maxlen=keep)

    def record(self, source: str, probability: float, ms: float) -> None:
        with self.lock:
            self.calls[source] += 1
            self.total_ms += ms
            self.last.appendleft(
                {
                    "time": datetime.now().strftime("%H:%M:%S"),
                    "from": "PhishGuard server" if source == "api" else "test form",
                    "probability": f"{round(probability * 100)} %",
                    "latencyMs": round(ms, 1),
                }
            )

    def snapshot(self) -> dict:
        with self.lock:
            total = sum(self.calls.values())
            return {
                "model": MODEL_ID,
                "modelVersion": state.get("version"),
                "device": state.get("device_name", DEVICE),
                "runningSince": self.started.strftime("%Y-%m-%d %H:%M:%S"),
                "calls": {
                    "total": total,
                    "fromServer": self.calls["api"],
                    "fromTestForm": self.calls["form"],
                },
                "averageLatencyMs": round(self.total_ms / total, 1) if total else None,
                "lastCalls": list(self.last),
            }


usage = Usage()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    torch.set_num_threads(max(1, os.cpu_count() or 1))
    state["tokenizer"] = AutoTokenizer.from_pretrained(MODEL_ID, revision=MODEL_REVISION)
    model = AutoModelForSequenceClassification.from_pretrained(MODEL_ID, revision=MODEL_REVISION)
    # fp16 on a GPU (fast, about 1 GB of video memory), fp32 on a CPU (fp16 is slow there).
    model = model.half() if DEVICE == "cuda" else model.float()
    state["model"] = model.to(DEVICE).eval()
    state["version"] = getattr(model.config, "phishguard_version", MODEL_REVISION or "unknown")
    state["device_name"] = f"cuda ({torch.cuda.get_device_name(0)})" if DEVICE == "cuda" else "cpu"
    yield


app = FastAPI(title="PhishGuard decision model", lifespan=lifespan)


class PredictRequest(BaseModel):
    text: str = Field(min_length=1, max_length=5000)


@app.get("/health")
def health() -> dict:
    return {
        "status": "ok",
        "model": MODEL_ID,
        "model_version": state.get("version"),
        "device": DEVICE,
    }


@app.get("/stats")
def stats() -> dict:
    return usage.snapshot()


@app.post("/predict")
def predict(body: PredictRequest, authorization: str = Header(default="")) -> dict:
    if API_TOKEN and not secrets.compare_digest(authorization, f"Bearer {API_TOKEN}"):
        raise HTTPException(status_code=401, detail="Invalid token")
    probability = scam_probability(body.text, source="api")
    return {"scam_probability": probability, "model_version": state["version"]}


def scam_probability(text: str, source: str) -> float:
    tokenizer, model = state["tokenizer"], state["model"]
    started = time.perf_counter()
    # A long message is read in overlapping parts: the most suspicious one gives the answer.
    inputs = tokenizer(
        text,
        truncation=True,
        max_length=MAX_LENGTH,
        stride=64,
        return_overflowing_tokens=True,
        padding=True,
        return_tensors="pt",
    )
    inputs.pop("overflow_to_sample_mapping")
    inputs = inputs.to(DEVICE)
    with torch.inference_mode():
        logits = model(**inputs).logits.float()
    probability = round(torch.softmax(logits, dim=-1)[:, 1].max().item(), 4)
    usage.record(source, probability, (time.perf_counter() - started) * 1000)
    return probability


def demo_answer(text: str) -> str:
    if not text.strip():
        return "Paste a message first."
    p = scam_probability(text[:5000], source="form")
    return f"Scam probability: {round(p * 100)} % (model {state['version']})"


def dashboard() -> tuple[str, list[list]]:
    s = usage.snapshot()
    latency = f"{s['averageLatencyMs']} ms" if s["averageLatencyMs"] is not None else "—"
    summary = (
        f"**Model** `{s['model']}` version **{s['modelVersion']}** on **{s['device']}**, "
        f"running since {s['runningSince']}\n\n"
        f"**{s['calls']['fromServer']}** predictions for the PhishGuard server · "
        f"{s['calls']['fromTestForm']} from the test form · average latency **{latency}**"
    )
    rows = [[c["time"], c["from"], c["probability"], c["latencyMs"]] for c in s["lastCalls"]]
    return summary, rows


with gr.Blocks(title="PhishGuard decision model") as demo:
    gr.Markdown(
        "# PhishGuard decision model\n"
        "Fine-tuned LLM that gives the probability that a message is a scam. "
        "In PhishGuard, fixed safety rules keep the last word."
    )
    with gr.Tab("Live usage"):
        summary_box = gr.Markdown()
        table = gr.Dataframe(
            headers=["Time", "From", "Scam probability", "Latency (ms)"],
            interactive=False,
            wrap=True,
        )
        timer = gr.Timer(2.0)
        timer.tick(dashboard, outputs=[summary_box, table])
        demo.load(dashboard, outputs=[summary_box, table])
    with gr.Tab("Try it"):
        message = gr.Textbox(label="Message (personal numbers already masked)", lines=4)
        answer = gr.Textbox(label="Decision model")
        gr.Button("Check", variant="primary").click(demo_answer, message, answer)

app = gr.mount_gradio_app(app, demo, path="/")

if __name__ == "__main__":
    # A Gradio Space runs "python app.py" and expects a web server on port 7860.
    uvicorn.run(app, host="0.0.0.0", port=7860)
