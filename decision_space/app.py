"""PhishGuard decision model API, run by a free Hugging Face Space (Gradio SDK, CPU basic).

POST /predict {"text": "..."} -> {"scam_probability": 0.97, "model_version": "v20261210-1200"}
The Space page (/) also shows a small test form, handy for a demo.

Settings (Space > Settings > Variables and secrets):
- MODEL_ID: the fine-tuned model on the Hub (training/finetune_decision.py --push ...).
- MODEL_REVISION: optional, a commit or tag of that repo, to pin a version.
- API_TOKEN (secret): when set, callers must send "Authorization: Bearer <API_TOKEN>";
  the PhishGuard server sends DECISION_MODEL_TOKEN.
- HF_TOKEN (secret): only if the model repo is private.
- DEVICE: "cuda" or "cpu"; by default the NVIDIA GPU when PyTorch sees one, else the CPU.
"""

import os
import secrets
from contextlib import asynccontextmanager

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


@asynccontextmanager
async def lifespan(_app: FastAPI):
    torch.set_num_threads(max(1, os.cpu_count() or 1))
    state["tokenizer"] = AutoTokenizer.from_pretrained(MODEL_ID, revision=MODEL_REVISION)
    model = AutoModelForSequenceClassification.from_pretrained(MODEL_ID, revision=MODEL_REVISION)
    # fp16 on a GPU (fast, about 1 GB of video memory), fp32 on a CPU (fp16 is slow there).
    model = model.half() if DEVICE == "cuda" else model.float()
    state["model"] = model.to(DEVICE).eval()
    state["version"] = getattr(model.config, "phishguard_version", MODEL_REVISION or "unknown")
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


@app.post("/predict")
def predict(body: PredictRequest, authorization: str = Header(default="")) -> dict:
    if API_TOKEN and not secrets.compare_digest(authorization, f"Bearer {API_TOKEN}"):
        raise HTTPException(status_code=401, detail="Invalid token")
    return {"scam_probability": scam_probability(body.text), "model_version": state["version"]}


def scam_probability(text: str) -> float:
    tokenizer, model = state["tokenizer"], state["model"]
    inputs = tokenizer(text, truncation=True, max_length=MAX_LENGTH, return_tensors="pt")
    inputs = inputs.to(DEVICE)
    with torch.inference_mode():
        logits = model(**inputs).logits.float()
    return round(torch.softmax(logits, dim=-1)[0, 1].item(), 4)


def demo_answer(text: str) -> str:
    if not text.strip():
        return "Paste a message first."
    p = scam_probability(text[:5000])
    return f"Scam probability: {round(p * 100)} % (model {state['version']})"


demo = gr.Interface(
    fn=demo_answer,
    inputs=gr.Textbox(label="Message (personal numbers already masked)", lines=4),
    outputs=gr.Textbox(label="Decision model"),
    title="PhishGuard decision model",
    description="Only the probability. In PhishGuard, fixed safety rules keep the last word.",
    flagging_mode="never",
)
app = gr.mount_gradio_app(app, demo, path="/")

if __name__ == "__main__":
    # A Gradio Space runs "python app.py" and expects a web server on port 7860.
    uvicorn.run(app, host="0.0.0.0", port=7860)
