# Facts on the sheet

Every on-screen value comes from the project's own code or from one live run, 19 Dec 2026, local server v1.7.0, Android emulator, app in French.

| On screen | Value | Source |
|---|---|---|
| Numéros masqués | 1 | App screen `footage/02-message-saisi.png` ("1 numéro personnel sera masqué") |
| Signes d'alerte | 6 / 12 | `footage/response.json`: 6 indicators with status DETECTED out of 12; app screen `06-details-signes.png` |
| Score de risque | 100 | `footage/response.json` `riskScore`; app screen `04-resultat-arnaque.png` |
| Verdict | Arnaque (FRAUDULENT) | `response.json` `level` |
| Rule that decided | LOOKALIKE_ON_RISKY_SITE | `response.json` `decidedBy` |
| Endpoint | POST /analyse | `server/phishguard_server/main.py`, `app/lib/core/services/api_client.dart` |
| Firestore collections | verdicts, feedback, known_scams, link_reputation | `server/phishguard_server/*.py` |
| Checks | Safe Browsing, VirusTotal, RDAP, look-alikes, text signals, Qwen2.5 + LoRA on ZeroGPU, Groq explanation | README, `analysis/` |

Checked and not used: total time of one analysis (7.9 s measured once); a single run is not a stable figure.
