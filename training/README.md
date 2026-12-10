# Entraîner le LLM de décision

PhishGuard utilise deux LLM :

| LLM | Rôle | Où il tourne |
| --- | --- | --- |
| **Décision** | dit si le message est une arnaque (probabilité de 0 à 1) | modèle affiné par nous, servi par un Space Hugging Face (`decision_space/`) |
| **Explication** | rédige le résumé, les raisons et les conseils | Groq (`gpt-oss-120b`), inchangé |

Le LLM de décision est un petit modèle multilingue (`Qwen/Qwen2.5-0.5B-Instruct`) affiné avec
LoRA sur les exemples étiquetés de la base (collection Firestore `training_examples`). Les règles
fixes gardent le dernier mot : il peut rendre un verdict plus sévère, jamais plus doux, et ne
contredit jamais un lien sur liste noire (`server/phishguard_server/analysis/rules.py`).

## 1. Remplir la base (PC, dossier `server`)

```powershell
# Jeux publics (environ 6 500 messages, déjà masqués et dédoublonnés)
.venv\Scripts\python -m phishguard_server.dataset import phishguard_server/data/training_seed.jsonl
# Un message vérifié par l'équipe (surtout des messages LÉGITIMES en français et en arabe)
.venv\Scripts\python -m phishguard_server.dataset add --label legit --text "Votre colis ... "
.venv\Scripts\python -m phishguard_server.dataset summary
```

Les signalements approuvés avec `python -m phishguard_server.review` y entrent aussi
automatiquement. Chaque exemple a une partition fixe (`train` 80 %, `test` 20 %) calculée à partir
de ses mots : toutes les copies d'une même campagne sont du même côté, et un message de `test`
n'est jamais utilisé pour l'entraînement.

**Point faible connu** : très peu de messages légitimes en français (11) et en arabe (151). Tant que
ce n'est pas corrigé, le modèle n'est activé que pour l'anglais (`DECISION_LANGUAGES=en`). Pour
activer le français, ajoutez au moins 100 à 200 vrais messages légitimes masqués (banque, opérateur,
livraison, administration, proches), puis réentraînez.

## 2. Exporter

```powershell
.venv\Scripts\python -m phishguard_server.dataset export ..\training\data
```

Écrit `train.jsonl`, `test.jsonl` et `dataset_info.json` (empreinte du jeu utilisé). Ces fichiers ne
sont pas commités (`training/data/` est ignoré par Git).

## 3. Entraîner sur Google Colab (GPU gratuit, 10 à 20 min)

Ouvrir `PhishGuard_decision_colab.ipynb` dans Colab, choisir **Exécution → Modifier le type
d'exécution → GPU T4**, puis exécuter les cellules dans l'ordre :

1. installe les bibliothèques et récupère ce dépôt ;
2. demande les trois fichiers exportés à l'étape 2 ;
3. demande un jeton Hugging Face avec le droit **Write** (huggingface.co → Settings → Access Tokens) ;
4. lance `finetune_decision.py` : entraînement, mesure sur `test`, envoi du modèle sur le Hub ;
5. télécharge `metrics.json`.

Le script affiche les résultats sur `test` (précision, rappel, fausses alertes, par langue) et la
liste des langues recommandées pour `DECISION_LANGUAGES`.

## 4. Enregistrer la version (PC)

```powershell
.venv\Scripts\python -m phishguard_server.dataset register-model metrics.json
```

La collection `model_versions` garde chaque modèle : date, jeu utilisé, résultats.

## 5. Publier le Space (une fois)

Voir `decision_space/README.md` : nouveau Space **Gradio** (gratuit ; Docker est payant),
`app.py` et `requirements.txt`, la variable `MODEL_ID` et le secret `API_TOKEN`. Son adresse est `https://<utilisateur>-<nom-du-space>.hf.space`.

## 6. Brancher le serveur

Dans `server/.env` (et dans Render → Environment) :

```
DECISION_MODEL_URL=https://<utilisateur>-<nom-du-space>.hf.space
DECISION_MODEL_TOKEN=<la même valeur que API_TOKEN du Space>
DECISION_LANGUAGES=en
```

Sans `DECISION_MODEL_URL`, le serveur décide avec les règles seules, comme avant.

## 7. Mesurer dans PhishGuard

```powershell
.venv\Scripts\python -m phishguard_server.evaluate ..\training\data\test.jsonl --online
```

Toujours sur `test.jsonl` : mesurer sur `public_set.jsonl` ou `training_seed.jsonl` compterait des
messages que le modèle a déjà vus pendant l'entraînement.

## Sources des données (`server/phishguard_server/data/training_seed.jsonl`)

Construit par `training/build_seed.py` :
- [SMS Phishing Data, NC State](https://github.com/wspr-ncsu/sms-phishing) (Nahapetyan et al., IEEE S&P 2024, MIT) ;
- [SMS Spam Collection, UCI](https://archive.ics.uci.edu/dataset/228/sms+spam+collection) (Almeida & Gómez Hidalgo, CC BY 4.0) : messages légitimes, et seulement les faux gains parmi les « spam » ;
- [Bilingual spam teaching dataset](https://github.com/Intisar3/spam-rules-ml-dl-llm) (Al Hinai, CC BY 4.0), arabe et anglais ;
- les messages écrits par l'équipe (`server/phishguard_server/data/eval_set.jsonl`).
