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
    P[Team phones' SMS] -->|sms_review + labelling| F
    W[Written examples] -->|import --train-only| F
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
- **Human-validated only.** Examples come from public labelled sets, team checks, SMS labelled
  one by one, or user reports approved in review. Nothing enters automatically. Examples written
  by the team are imported with `--train-only`, so the test split holds real messages only.

The seed set (`server/phishguard_server/data/training_seed.jsonl`, 6,466 messages) is built by
[`build_seed.py`](build_seed.py) from:

| Source | License | Used for |
| --- | --- | --- |
| [SMS Phishing Data](https://github.com/wspr-ncsu/sms-phishing) (Nahapetyan et al., IEEE S&P 2024) | MIT | Scams confirmed by VirusTotal / APWG, English and French |
| [SMS Spam Collection](https://archive.ics.uci.edu/dataset/228/sms+spam+collection) (Almeida & Gómez Hidalgo) | CC BY 4.0 | Legitimate SMS, and prize scams only (marketing excluded) |
| [Bilingual spam teaching dataset](https://github.com/Intisar3/spam-rules-ml-dl-llm) (Al Hinai) | CC BY 4.0 | Arabic and English scams and legitimate messages |
| PhishGuard team messages (`eval_set.jsonl`) | — | French examples |
| A team member's own SMS (iPhone backup, `sms_review`) | private, not in the repository | Real French and Arabic messages, masked and reviewed one by one |
| Tunisian-style examples written for PhishGuard | — | Job, parcel, bank and prize scams with look-alike legitimate messages; training split only |

The seed set alone is mostly English. With the reviewed SMS and the written examples, the
training base used for `v20261211-1155` holds 8,195 messages:

| Language | Scam | Legitimate |
| --- | --- | --- |
| English | 1,715 | 4,362 |
| Arabic | 138 | 812 |
| French | 210 | 958 |

## Results (model `v20261211-1155`)

Measured on the 1,611 test messages: real messages only, never seen during training.

| Threshold | Precision | Recall | False-alarm rate |
| --- | --- | --- | --- |
| 50 % (server: `SUSPICIOUS`) | 0.975 | 0.980 | 0.8 % |
| 85 % (server: `FRAUDULENT`) | 0.985 | 0.966 | 0.5 % |

| Language | Test messages (legitimate) | Precision | Recall | False alarms | Enabled |
| --- | --- | --- | --- | --- | --- |
| English | 1,205 (868) | 0.991 | 0.988 | 0.3 % | yes |
| French | 226 (182) | 0.977 | 0.977 | 0.5 % | yes |
| Arabic | 180 (155) | 0.786 | 0.880 | 3.9 % | no |

A language is enabled (`DECISION_LANGUAGES`) only with at least 30 legitimate test messages and
a false-alarm rate of 3 % or less.

**What the French data changed.** The previous model (`v20261210-2022`, English only) gave a
French "work from home, 200 DT a day, contact us on WhatsApp" message a 0.04 % scam probability;
this one gives 99.6 %. Arabic false alarms moved from 7.4 % to 3.9 %, still above the limit.

**Known limits.** Most legitimate French and Arabic test messages come from one mobile operator,
so false-alarm rates on other senders may be higher. Arabic needs more real scams before it can
be enabled. The English test data comes from the same public sources as its training data.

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
# iPhone: backup made with Apple Devices / iTunes (if it is encrypted, the password is asked)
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
[`PhishGuard_decision_colab.ipynb`](PhishGuard_decision_colab.ipynb), or on a local NVIDIA GPU
(Windows works; about 10 minutes on an RTX 4070 laptop GPU). Local training keeps the team's
SMS on the PC:

```powershell
pip install torch --index-url https://download.pytorch.org/whl/cu128
pip install transformers peft datasets accelerate huggingface_hub
$env:HF_HOME = "D:\hf-cache"        # where the base model is cached (about 1 GB)
python finetune_decision.py --train data/train.jsonl --test data/test.jsonl --out out
```

The script holds out 10 % of the training set to pick the best epoch, weights the loss by
class, measures on the test split at the server's thresholds, merges the LoRA adapters, and
writes the model with a model card and `metrics.json`. It ends with the recommended
`DECISION_LANGUAGES`. Compare `metrics.json` with the current model, then publish (or train
with `--push <hf-user>/phishguard-decision`):

```powershell
hf auth login                        # a token with Write access
hf upload <hf-user>/phishguard-decision out\model . --commit-message "<version>"
```

**4. Register** the version and its results in Firestore:

```powershell
.venv\Scripts\python -m phishguard_server.dataset register-model ..\training\out\metrics.json
```

**5. Serve and connect** it: see [`../decision_space/README.md`](../decision_space/README.md) (restart
the Space so it loads the new version), then set `DECISION_MODEL_URL`, `DECISION_MODEL_TOKEN`
and `DECISION_LANGUAGES` (the recommended languages) for the server.

**6. Evaluate in PhishGuard**, always on the test split:

```powershell
.venv\Scripts\python -m phishguard_server.evaluate ..\training\data\test.jsonl --online
```
