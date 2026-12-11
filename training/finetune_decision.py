"""Fine-tunes the PhishGuard decision model (a small multilingual LLM + LoRA) on Colab.

    python finetune_decision.py --train train.jsonl --test test.jsonl --out out \
        --push rayenbm04/phishguard-decision

train.jsonl / test.jsonl come from `python -m phishguard_server.dataset export` (never edit
them by hand: the test split must stay the one the database decided). See training/README.md.

What it does:
1. Loads the base model (default Qwen/Qwen2.5-0.5B-Instruct) with a 2-class head.
2. Trains LoRA adapters (and the head) on train.jsonl; 10 % of it is kept aside to pick
   the best epoch. test.jsonl is never seen during training.
3. Measures the model on test.jsonl: precision, recall, false-positive rate, per language,
   at the thresholds the server uses (0.5 = suspicious, 0.85 = scam).
4. Merges the adapters into the model, saves it with metrics.json and a model card, and
   optionally uploads it to the Hugging Face Hub (read by the decision Space).
"""

import argparse
import json
import os
import random
from datetime import datetime, timezone
from pathlib import Path

# Recent transformers swap layers for "Hub kernels" while training; some need Triton,
# which does not exist on Windows. The plain PyTorch layers are fast enough for this model.
os.environ.setdefault("USE_HUB_KERNELS", "NO")

import numpy as np  # noqa: E402
import torch  # noqa: E402
from datasets import Dataset  # noqa: E402
from peft import LoraConfig, TaskType, get_peft_model  # noqa: E402
from transformers import (  # noqa: E402
    AutoModelForSequenceClassification,
    AutoTokenizer,
    DataCollatorWithPadding,
    Trainer,
    TrainingArguments,
)

LABELS = {"legit": 0, "scam": 1}
SCAM_THRESHOLD = 0.85  # Same values as server/phishguard_server/analysis/rules.py.
SUSPICIOUS_THRESHOLD = 0.5
SAFE_THRESHOLD = 0.15
# A language is recommended for DECISION_LANGUAGES only with enough legitimate test messages
# and few false alarms on them.
MIN_LEGIT_IN_TEST = 30
MAX_FALSE_ALARM_RATE = 0.03


def load(path: Path) -> list[dict]:
    rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line]
    return [r for r in rows if r.get("label") in LABELS]


def metrics_at(probabilities: np.ndarray, labels: np.ndarray, threshold: float) -> dict:
    predicted = probabilities >= threshold
    tp = int(np.sum(predicted & (labels == 1)))
    fp = int(np.sum(predicted & (labels == 0)))
    fn = int(np.sum(~predicted & (labels == 1)))
    tn = int(np.sum(~predicted & (labels == 0)))
    precision = tp / (tp + fp) if tp + fp else None
    recall = tp / (tp + fn) if tp + fn else None
    f1 = (
        2 * precision * recall / (precision + recall)
        if precision and recall and precision + recall
        else None
    )
    return {
        "threshold": threshold,
        "precision": _round(precision),
        "recall": _round(recall),
        "f1": _round(f1),
        "falseAlarmRate": _round(fp / (fp + tn) if fp + tn else None),
        "confusion": {
            "truePositive": tp,
            "falsePositive": fp,
            "falseNegative": fn,
            "trueNegative": tn,
        },
    }


def _round(value: float | None) -> float | None:
    return None if value is None else round(value, 3)


def evaluate(rows: list[dict], probabilities: np.ndarray) -> dict:
    labels = np.array([LABELS[r["label"]] for r in rows])
    result = {
        "messages": len(rows),
        "suspicious": metrics_at(probabilities, labels, SUSPICIOUS_THRESHOLD),
        "scam": metrics_at(probabilities, labels, SCAM_THRESHOLD),
        # Legitimate messages the server would still call SAFE (probability <= 15 %).
        "legitConfidentlySafe": _round(
            float(np.mean(probabilities[labels == 0] <= SAFE_THRESHOLD))
            if np.any(labels == 0)
            else None
        ),
        "byLanguage": {},
    }
    for language in sorted({r["language"] for r in rows}):
        idx = np.array([r["language"] == language for r in rows])
        legit = int(np.sum(labels[idx] == 0))
        at = metrics_at(probabilities[idx], labels[idx], SUSPICIOUS_THRESHOLD)
        result["byLanguage"][language] = {
            "messages": int(np.sum(idx)),
            "legitMessages": legit,
            **at,
            "recommended": bool(
                legit >= MIN_LEGIT_IN_TEST
                and at["falseAlarmRate"] is not None
                and at["falseAlarmRate"] <= MAX_FALSE_ALARM_RATE
            ),
        }
    result["recommendedLanguages"] = [
        lang for lang, m in result["byLanguage"].items() if m["recommended"]
    ]
    return result


class WeightedTrainer(Trainer):
    """Cross-entropy weighted by class: scams are fewer than legitimate messages."""

    def __init__(self, *args, class_weights: torch.Tensor, **kwargs):
        super().__init__(*args, **kwargs)
        self.class_weights = class_weights

    def compute_loss(self, model, inputs, return_outputs=False, **kwargs):
        labels = inputs.pop("labels")
        outputs = model(**inputs)
        loss_fn = torch.nn.CrossEntropyLoss(weight=self.class_weights.to(outputs.logits.device))
        loss = loss_fn(outputs.logits.float(), labels)
        return (loss, outputs) if return_outputs else loss


def predict(model, tokenizer, texts: list[str], max_length: int, batch: int = 32) -> np.ndarray:
    model.eval()
    device = next(model.parameters()).device
    out = []
    with torch.no_grad():
        for i in range(0, len(texts), batch):
            enc = tokenizer(
                texts[i : i + batch],
                truncation=True,
                max_length=max_length,
                padding=True,
                return_tensors="pt",
            ).to(device)
            logits = model(**enc).logits.float()
            out.append(torch.softmax(logits, dim=-1)[:, 1].cpu().numpy())
    return np.concatenate(out) if out else np.array([])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--train", type=Path, required=True)
    parser.add_argument("--test", type=Path, required=True)
    parser.add_argument("--out", type=Path, default=Path("out"))
    parser.add_argument("--base", default="Qwen/Qwen2.5-0.5B-Instruct")
    parser.add_argument("--version", default=datetime.now(timezone.utc).strftime("v%Y%m%d-%H%M"))
    parser.add_argument("--epochs", type=float, default=2)
    parser.add_argument("--lr", type=float, default=2e-4)
    parser.add_argument("--batch", type=int, default=16)
    parser.add_argument("--max-length", type=int, default=256)
    parser.add_argument("--lora-r", type=int, default=16)
    parser.add_argument("--push", help="Hugging Face repo id to upload the model to")
    parser.add_argument("--private", action="store_true", help="private repo on the Hub")
    parser.add_argument("--seed", type=int, default=42)
    args = parser.parse_args()

    random.seed(args.seed)
    np.random.seed(args.seed)
    torch.manual_seed(args.seed)

    train_rows, test_rows = load(args.train), load(args.test)
    random.shuffle(train_rows)
    n_val = max(1, len(train_rows) // 10)
    val_rows, fit_rows = train_rows[:n_val], train_rows[n_val:]
    print(f"train {len(fit_rows)}, validation {len(val_rows)}, test {len(test_rows)}")

    tokenizer = AutoTokenizer.from_pretrained(args.base)
    if tokenizer.pad_token is None:
        tokenizer.pad_token = tokenizer.eos_token
    model = AutoModelForSequenceClassification.from_pretrained(
        args.base,
        num_labels=2,
        id2label={v: k for k, v in LABELS.items()},
        label2id=LABELS,
    )
    # Recent transformers load Qwen in bfloat16 (its saved dtype). The T4 GPU trains in fp16
    # mixed precision, whose gradient scaler refuses bfloat16 weights: keep fp32 master
    # weights (the 0.5B model then takes about 2 GB, far below the T4's 15 GB).
    model = model.float()
    model.config.pad_token_id = tokenizer.pad_token_id
    model = get_peft_model(
        model,
        LoraConfig(
            task_type=TaskType.SEQ_CLS,  # Also trains the new classification head.
            r=args.lora_r,
            lora_alpha=2 * args.lora_r,
            lora_dropout=0.05,
            target_modules=["q_proj", "k_proj", "v_proj", "o_proj"],
        ),
    )
    model.print_trainable_parameters()

    def to_dataset(rows: list[dict]) -> Dataset:
        ds = Dataset.from_dict(
            {"text": [r["text"] for r in rows], "label": [LABELS[r["label"]] for r in rows]}
        )
        return ds.map(
            lambda b: tokenizer(b["text"], truncation=True, max_length=args.max_length),
            batched=True,
            remove_columns=["text"],
        )

    counts = np.bincount([LABELS[r["label"]] for r in fit_rows], minlength=2)
    class_weights = torch.tensor(counts.sum() / (2 * np.maximum(counts, 1)), dtype=torch.float)

    def compute_metrics(prediction) -> dict:
        logits, labels = prediction
        probabilities = torch.softmax(torch.tensor(logits).float(), dim=-1)[:, 1].numpy()
        m = metrics_at(probabilities, labels, SUSPICIOUS_THRESHOLD)
        return {"f1": m["f1"] or 0.0, "precision": m["precision"] or 0.0}

    trainer = WeightedTrainer(
        model=model,
        args=TrainingArguments(
            output_dir=str(args.out / "checkpoints"),
            num_train_epochs=args.epochs,
            learning_rate=args.lr,
            per_device_train_batch_size=args.batch,
            per_device_eval_batch_size=args.batch * 2,
            eval_strategy="epoch",
            save_strategy="epoch",
            save_total_limit=1,
            load_best_model_at_end=True,
            metric_for_best_model="f1",
            fp16=torch.cuda.is_available(),
            logging_steps=50,
            report_to=[],
            seed=args.seed,
        ),
        train_dataset=to_dataset(fit_rows),
        eval_dataset=to_dataset(val_rows),
        data_collator=DataCollatorWithPadding(tokenizer),
        compute_metrics=compute_metrics,
        class_weights=class_weights,
    )
    trainer.train()

    probabilities = predict(model, tokenizer, [r["text"] for r in test_rows], args.max_length)
    test_metrics = evaluate(test_rows, probabilities)
    print(json.dumps(test_metrics, indent=2))

    # Saved in fp16: half the size to upload (about 1 GB); the Space loads it back in fp32.
    merged = model.merge_and_unload().to(torch.float16)
    merged.config.phishguard_version = args.version
    model_dir = args.out / "model"
    merged.save_pretrained(model_dir)
    tokenizer.save_pretrained(model_dir)

    info_file = args.train.parent / "dataset_info.json"
    metrics = {
        "version": args.version,
        "trainedAt": datetime.now(timezone.utc).isoformat(),
        "baseModel": args.base,
        "repo": args.push,
        "hyperparameters": {
            "epochs": args.epochs,
            "learningRate": args.lr,
            "batch": args.batch,
            "maxLength": args.max_length,
            "loraR": args.lora_r,
        },
        "trainMessages": len(fit_rows),
        "validationMessages": len(val_rows),
        "dataset": json.loads(info_file.read_text()) if info_file.is_file() else None,
        "test": test_metrics,
    }
    (args.out / "metrics.json").write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    (model_dir / "README.md").write_text(model_card(metrics), encoding="utf-8")
    print(f"Saved to {model_dir}; recommended DECISION_LANGUAGES="
          f"{','.join(test_metrics['recommendedLanguages']) or '(none)'}")  # fmt: skip

    if args.push:
        from huggingface_hub import HfApi

        api = HfApi()
        api.create_repo(args.push, private=args.private, exist_ok=True)
        api.upload_folder(
            folder_path=str(model_dir), repo_id=args.push, commit_message=f"{args.version}"
        )
        print(f"Uploaded to https://huggingface.co/{args.push}")


def model_card(metrics: dict) -> str:
    t = metrics["test"]
    rows = "\n".join(
        f"| {lang} | {m['messages']} | {m['precision']} | {m['recall']} | {m['falseAlarmRate']} |"
        for lang, m in t["byLanguage"].items()
    )
    return f"""---
license: apache-2.0
base_model: {metrics["baseModel"]}
pipeline_tag: text-classification
language: [fr, ar, en]
---

# PhishGuard decision model {metrics["version"]}

Says whether an SMS or chat message is a scam (label 1) or legitimate (label 0). Fine-tuned
with LoRA from {metrics["baseModel"]} on {metrics["trainMessages"]} masked, labelled messages
(public sets NCSU SMS phishing, UCI SMS Spam Collection, Al Hinai bilingual set, and messages
validated by the PhishGuard team). Personal numbers are replaced by [PHONE], [CARD], [ACCOUNT],
[CIN] tags.

In PhishGuard its answer is weighed by fixed safety rules: it can make a verdict stricter,
never milder, and never overrules a blacklisted link.

## Test results ({t["messages"]} messages never seen in training)

At 50 %: precision {t["suspicious"]["precision"]}, recall {t["suspicious"]["recall"]},
false-alarm rate {t["suspicious"]["falseAlarmRate"]}.
At 85 %: precision {t["scam"]["precision"]}, recall {t["scam"]["recall"]}.

| Language | Messages | Precision | Recall | False alarms |
| --- | --- | --- | --- | --- |
{rows}

Recommended languages: {", ".join(t["recommendedLanguages"]) or "none yet"}.
"""


if __name__ == "__main__":
    main()
