"""PhishGuard decision model API, run by a Hugging Face Space (Docker, CPU).

POST /predict {"text": "..."} -> {"scam_probability": 0.97, "model_version": "v20261210-1200"}

Settings (Space > Settings > Variables and secrets):
- MODEL_ID: the fine-tuned model on the Hub (training/finetune_decision.py --push ...).
- MODEL_REVISION: optional, a commit or tag of that repo, to pin a version.
- API_TOKEN (secret): when set, callers must send "Authorization: Bearer <API_TOKEN>";
  the PhishGuard server sends DECISION_MODEL_TOKEN.
- HF_TOKEN (secret): only if the model repo is private.
"""

import os
import secrets
from contextlib import asynccontextmanager

import torch
from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, Field
from transformers import AutoModelForSequenceClassification, AutoTokenizer

MODEL_ID = os.environ.get("MODEL_ID", "rayenbm04/phishguard-decision")
MODEL_REVISION = os.environ.get("MODEL_REVISION") or None
API_TOKEN = os.environ.get("API_TOKEN", "")
MAX_LENGTH = 256
state: dict = {}


@asynccontextmanager
async def lifespan(_app: FastAPI):
    torch.set_num_threads(max(1, os.cpu_count() or 1))
    state["tokenizer"] = AutoTokenizer.from_pretrained(MODEL_ID, revision=MODEL_REVISION)
    model = AutoModelForSequenceClassification.from_pretrained(MODEL_ID, revision=MODEL_REVISION)
    state["model"] = model.float().eval()
    state["version"] = getattr(model.config, "phishguard_version", MODEL_REVISION or "unknown")
    yield


app = FastAPI(title="PhishGuard decision model", lifespan=lifespan)


class PredictRequest(BaseModel):
    text: str = Field(min_length=1, max_length=5000)


@app.get("/")
@app.get("/health")
def health() -> dict:
    return {"status": "ok", "model": MODEL_ID, "model_version": state.get("version")}


@app.post("/predict")
def predict(body: PredictRequest, authorization: str = Header(default="")) -> dict:
    if API_TOKEN and not secrets.compare_digest(authorization, f"Bearer {API_TOKEN}"):
        raise HTTPException(status_code=401, detail="Invalid token")
    tokenizer, model = state["tokenizer"], state["model"]
    inputs = tokenizer(body.text, truncation=True, max_length=MAX_LENGTH, return_tensors="pt")
    with torch.inference_mode():
        logits = model(**inputs).logits.float()
    probability = torch.softmax(logits, dim=-1)[0, 1].item()
    return {"scam_probability": round(probability, 4), "model_version": state["version"]}
