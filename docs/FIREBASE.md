# Firebase (Firestore) comme base de données du serveur

Le serveur garde huit collections dans Firestore au lieu de fichiers (perdus à chaque
redéploiement sur Render). L'application ne change pas : pas de compte, pas de clé Firebase
dans l'APK, l'historique reste sur le téléphone. Seul le serveur parle à Firebase.

| Collection | Contenu | Jamais stocké |
| --- | --- | --- |
| `verdicts` | id, niveau, score, date, langue (pour `/stats`) | le message |
| `feedback` | note, commentaire, signalement oui/non | le message |
| `scam_candidates` | texte **masqué** d'un message signalé comme arnaque, à relire | numéros personnels |
| `scam_reviews` | décision de l'équipe sur chaque signalement (approuvé / rejeté) | le message |
| `known_texts` | textes masqués d'arnaques **approuvés par l'équipe** | numéros personnels |
| `training_examples` | messages masqués **étiquetés** (arnaque / légitime) qui entraînent le LLM de décision, avec leur partition `train` / `test` | numéros personnels |
| `model_versions` | chaque modèle entraîné : date, jeu utilisé, résultats sur `test` | les messages |
| `known_links` | site (ou page exacte sur un site partagé) d'une arnaque confirmée par Safe Browsing ou VirusTotal | le message, la partie `?…` du lien |

## Mise en place (une fois, ~10 minutes, gratuit : offre Spark)

1. https://console.firebase.google.com → **Ajouter un projet** → `phishguard` (Google Analytics : non).
2. **Build → Firestore Database → Créer une base de données** → mode **production**,
   région **europe-west1** (ou `eur3`).
3. Onglet **Règles** : coller le contenu de `firebase/firestore.rules`, **Publier**
   (tout accès refusé sauf au serveur).
4. **⚙ Paramètres du projet → Comptes de service → Générer une nouvelle clé privée**
   → un fichier `.json` est téléchargé. **Ne jamais le commiter.**
5. Mettre la clé dans la variable `FIREBASE_SERVICE_ACCOUNT` :
   - **Render** : service `phishguard-server` → **Environment** → ajouter
     `FIREBASE_SERVICE_ACCOUNT` et coller le contenu entier du fichier `.json`.
   - **PC** (`server/.env`, sur une ligne) : la version base64 du fichier :
     ```powershell
     [Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\chemin\cle.json"))
     ```
6. Vérifier : `https://<serveur>/health` doit répondre `"storage": "firestore"`.
   S'il répond `"files"`, la clé est absente ou invalide (voir les logs Render).

## Comportement en cas de panne

- Firestore injoignable : l'analyse fonctionne quand même (le verdict n'est juste pas compté),
  `/feedback` et `/stats` répondent 503 (l'app affiche « Envoi impossible »).
- Clé invalide : le serveur démarre quand même et garde les données dans des fichiers ;
  `/health` affiche `"storage": "files"`.
