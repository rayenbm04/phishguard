# Decision LLM: data, training and evaluation

PhishGuard uses two language models with separate jobs:

| Model | Job | Runs on |
| --- | --- | --- |
| **Decision LLM** | Probability that a masked message is a scam | Our fine-tuned model, served by [`../decision_space`](../decision_space/README.md) |
| **Explanation LLM** | Summary, reasons and advice in the user's language | Groq (`gpt-oss-120b`), unchanged |

The decision LLM is `Qwen/Qwen2.5-0.5B-Instruct` with a two-class head, fine-tuned with LoRA
on the labelled examples stored in Firestore (`training_examples`). Its answer is one piece of
evidence: the server's safety rules let it make a verdict stricter, never milder, and never
let it overrule hard evidence such as a blacklisted link
([`rules.py`](../server/phishguard_server/analysis/rules.py)).

## Pipeline

```mermaid
flowchart LR
    S[Public labelled sets] -->|build_seed.py| J[training_seed.jsonl]
    J -->|dataset import| F[(Firestore<br/>training_examples)]
    R[Reviewed user reports] -->|review| F
    T[Team-checked messages] -->|dataset add| F
    F -->|dataset export| E[train.jsonl / test.jsonl]
    E -->|finetune_decision.py| M[Model + metrics.json]
    M -->|Hugging Face Hub| D[Decision service]
    M -->|dataset register-model| V[(Firestore<br/>model_versions)]
```

## Dataset

Each example holds the masked text, a label (`scam` / `legit`), its language, source, who
validated it and its split. Design choices that keep the evaluation honest:

- **Same masking as the app.** Card, account, phone and ID numbers become `[CARD]`,
  `[ACCOUNT]`, `[PHONE]`, `[CIN]`, so the model trains on what it will receive.
- **Split by campaign, fixed forever.** The train/test split (80/20) is derived from a hash
  of the message's first meaningful words, so all copies of a campaign (other codes, names,
  amounts) land on the same side and a test message never appears in training.
- **De-duplicated and capped.** Identical wordings are stored once, and at most 3 copies of
  one campaign are kept, so a template sent thousands of times does not dominate.
- **Human-validated only.** Examples come from public labelled sets, team checks, or user
  reports approved in review. Nothing enters automatically.

The seed set (`server/phishguard_server/data/training_seed.jsonl`, 6,466 messages) is built by
[`build_seed.py`](build_seed.py) from:

| Source | License | Used for |
| --- | --- | --- |
| [SMS Phishing Data](https://github.com/wspr-ncsu/sms-phishing) (Nahapetyan et al., IEEE S&P 2024) | MIT | Scams confirmed by VirusTotal / APWG, English and French |
| [SMS Spam Collection](https://archive.ics.uci.edu/dataset/228/sms+spam+collection) (Almeida & Gómez Hidalgo) | CC BY 4.0 | Legitimate SMS, and prize scams only (marketing excluded) |
| [Bilingual spam teaching dataset](https://github.com/Intisar3/spam-rules-ml-dl-llm) (Al Hinai) | CC BY 4.0 | Arabic and English scams and legitimate messages |
| PhishGuard team messages (`eval_set.jsonl`) | — | French examples |

| Language | Scam | Legitimate |
| --- | --- | --- |
| English | 1,715 | 4,313 |
| Arabic | 108 | 151 |
| French | 168 | 11 |

## Results (model `v20261210-2022`)

Measured on the 1,293 test messages, never seen during training.

| Threshold | Precision | Recall | False-alarm rate |
| --- | --- | --- | --- |
| 50 % (server: `SUSPICIOUS`) | 0.975 | 0.973 | 1.1 % |
| 85 % (server: `FRAUDULENT`) | 0.987 | 0.973 | — |

| Language | Test messages | Precision | Recall | False alarms | Enabled |
| --- | --- | --- | --- | --- | --- |
| English | 1,198 | 0.977 | 0.991 | 0.9 % | yes |
| Arabic | 52 | 0.895 | 0.680 | 7.4 % | no |
| French | 43 | 1.000 | 1.000 | not measurable | no |

A language is enabled (`DECISION_LANGUAGES`) only with at least 30 legitimate test messages and
a false-alarm rate of 3 % or less. French has no legitimate message in its test split yet, so
its false-alarm rate cannot be measured.

**Known limits.** The English test data comes from the same public sources as the training
data, so real-world accuracy will be lower. Scam styles absent from training are missed: a
link-free "Hi mum, new number" message scores 5 %. Adding a few dozen such examples, and
100 to 200 legitimate French messages, then retraining, are the next steps.

## Reproduce

**1. Fill the database** (from `server/`):

```powershell
.venv\Scripts\python -m phishguard_server.dataset import phishguard_server/data/training_seed.jsonl
.venv\Scripts\python -m phishguard_server.dataset add --label legit --text "..."
.venv\Scripts\python -m phishguard_server.dataset summary
```

**Add your own SMS** (the fastest way to get real French and Arabic messages). Everything runs
on your PC; nothing is uploaded:

```powershell
# iPhone: unencrypted backup made with Apple Devices / iTunes
.venv\Scripts\python -m phishguard_server.sms_review --iphone-backup "<backup folder>" -o review.csv
# Android: XML from the "SMS Backup & Restore" app
.venv\Scripts\python -m phishguard_server.sms_review --android-xml sms.xml -o review.csv
```

It keeps received messages from services (bank, operator, delivery...), masks numbers, removes
duplicates and adds PhishGuard's own verdict as a hint. Open `review.csv`, write `scam` or `legit`
in the `label` column (other rows are left out), remove any name, then import it:

```powershell
.venv\Scripts\python -m phishguard_server.dataset import review.csv --source "team SMS" --by "<name>"
```

Machine-translated texts are imported with `--train-only`, so the test split only holds real messages.

**2. Export** `train.jsonl`, `test.jsonl` and `dataset_info.json` (fingerprint of the exact set):

```powershell
.venv\Scripts\python -m phishguard_server.dataset export ..\training\data
```

**3. Train**, either on Google Colab (free T4 GPU, about 15 minutes) with
[`PhishGuard_decision_colab.ipynb`](PhishGuard_decision_colab.ipynb), or on a local NVIDIA GPU:

```powershell
pip install torch --index-url https://download.pytorch.org/whl/cu128
pip install transformers peft datasets accelerate huggingface_hub
python finetune_decision.py --train data/train.jsonl --test data/test.jsonl --out out --push <hf-user>/phishguard-decision
```

The script holds out 10 % of the training set to pick the best epoch, weights the loss by
class, measures on the test split at the server's thresholds, merges the LoRA adapters, and
uploads the model with a model card.

**4. Register** the version and its results in Firestore:

```powershell
.venv\Scripts\python -m phishguard_server.dataset register-model ..\training\out\metrics.json
```

**5. Serve and connect** it: see [`../decision_space/README.md`](../decision_space/README.md), then set
`DECISION_MODEL_URL`, `DECISION_MODEL_TOKEN` and `DECISION_LANGUAGES` for the server.

**6. Evaluate in PhishGuard**, always on the test split:

```powershell
.venv\Scripts\python -m phishguard_server.evaluate ..\training\data\test.jsonl --online
```
