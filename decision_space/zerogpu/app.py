"""PhishGuard decision model on a free Hugging Face ZeroGPU Space (Gradio SDK).

On the free tier, Gradio Spaces run on ZeroGPU: a GPU is attached only while a function
decorated with @spaces.GPU runs. The PhishGuard server calls it through the Gradio API
(DECISION_MODEL_API=gradio) with a Hugging Face token, so the GPU time is counted against
that account's free daily quota:

    POST /gradio_api/call/predict  {"data": ["<masked message>"]}  ->  {"event_id": "..."}
    GET  /gradio_api/call/predict/<event_id>  ->  event: complete
         data: [{"scam_probability": 0.97, "model_version": "v..."}]

Variables (Space > Settings): MODEL_ID, optional MODEL_REVISION; HF_TOKEN secret only for a
private model. Outside ZeroGPU (no "spaces" GPU), it runs on the CPU, for local tests.
"""

import os

import gradio as gr
import spaces
import torch
from transformers import AutoModelForSequenceClassification, AutoTokenizer

MODEL_ID = os.environ.get("MODEL_ID", "rayenbm04/phishguard-decision")
MODEL_REVISION = os.environ.get("MODEL_REVISION") or None
MAX_LENGTH = 256
DEVICE = "cuda" if torch.cuda.is_available() else "cpu"

tokenizer = AutoTokenizer.from_pretrained(MODEL_ID, revision=MODEL_REVISION)
model = AutoModelForSequenceClassification.from_pretrained(MODEL_ID, revision=MODEL_REVISION)
VERSION = getattr(model.config, "phishguard_version", MODEL_REVISION or "unknown")
# On ZeroGPU the model is moved to "cuda" at startup; the real GPU is attached per call.
model = (model.half() if DEVICE == "cuda" else model.float()).to(DEVICE).eval()


@spaces.GPU(duration=10)
def scam_probability(text: str) -> float:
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
    return round(torch.softmax(logits, dim=-1)[:, 1].max().item(), 4)


def predict(text: str) -> dict:
    text = (text or "").strip()[:5000]
    if not text:
        raise gr.Error("Paste a message first.")
    return {"scam_probability": scam_probability(text), "model_version": VERSION}


demo = gr.Interface(
    fn=predict,
    inputs=gr.Textbox(label="Message (personal numbers already masked)", lines=4),
    outputs=gr.JSON(label="Decision model"),
    title="PhishGuard decision model",
    description="Probability that the message is a scam. In PhishGuard, fixed safety rules "
    "keep the last word.",
    flagging_mode="never",
    api_name="predict",
)

if __name__ == "__main__":
    demo.queue(max_size=20).launch()
