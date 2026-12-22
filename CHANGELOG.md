# Historique des versions

Chaque version correspond à une étape du plan de travail et à une étiquette Git.

## v1.7.2 — Corrections de sécurité et de fiabilité
- Liens : les liens avec « @ », avec « \ », avec une extension peu courante (.ru, .tk, .store…) ou qui ne diffèrent que par les majuscules sont maintenant tous vérifiés. Un message dont certains liens n'ont pas pu être vérifiés n'est jamais « sûr ».
- Moins de fausses alertes : les mots sont comparés entiers (« won't » n'est plus « won »), une année n'est plus un numéro de téléphone, et les vrais sites comme laposte.fr ou impots.gouv.fr ne sont plus pris pour des imitations.
- Vie privée : les numéros écrits par paires (55 12 34 56), les numéros étrangers et les commentaires d'avis sont masqués ; l'historique n'est plus copié dans la sauvegarde Android.
- Captures d'écran : un texte trop long est coupé à 5 000 caractères avec un message, et « Modifier le message » garde le texte après un échec.
- Serveur : une réponse mal formée de l'IA, un contrôle trop lent ou une panne de Firestore ne bloquent plus le verdict ; 30 requêtes par minute et par adresse IP au maximum.
- Modèle de décision : les longs messages sont lus en entier (le Space Hugging Face est à mettre à jour).
- L'app et le serveur passent en 1.7.2.

## v1.7.1 — Correctif des filtres
- Historique : le filtre sélectionné (« Tout », « Arnaque », « Semble sûr »…) devenait illisible, son texte restait foncé sur le fond foncé. Le texte passe maintenant en clair quand le filtre est choisi, pour tous les filtres de l'app.
- L'app passe en 1.7.1 ; le serveur reste en 1.7.0, inchangé.

## v1.7 — Nouveau logo
- Nouveau logo : une bulle de message blanche avec une coche découpée, sur l'émeraude de l'app. Il remplace le bouclier sur l'écran de démarrage, l'introduction, l'accueil et la page « À propos ».
- Icône de l'app enfin personnalisée (plus l'icône Flutter par défaut) : icône adaptative Android avec version monochrome pour les icônes à thème (Android 13 et plus), et icônes iOS.
- Les sources du logo sont dans `app/brand/`, avec la commande pour régénérer les icônes.
- Dépôt : maquette émeraude (`design/mockup/`) et outils de design Astryx (`package.json`), hors de l'app.
- Le serveur passe aussi en 1.7.0 (même numéro que l'app), sans autre changement.

## v1.6 — Nouvelle identité émeraude
- Nouvelle palette émeraude et blanc chaud, en thème clair et sombre, qui remplace le navy / bleu de la v1.2.
- Couleurs de verdict revues : rouge pour une arnaque, ambre pour suspect, vert feuille pour sûr (distinct de l'émeraude de la marque), ocre pour incertain. Un verdict est toujours accompagné de son icône et de son mot, jamais de la couleur seule.
- Boutons et bordures dans le style Astryx : bouton principal émeraude plein, bouton secondaire à fond gris translucide sans bordure, survol et appui en léger voile (sans ondulation), coins de 10 px. Cartes avec un filet de 1 px et sans ombre ; champs avec une bordure fine et un anneau émeraude quand on écrit.
- Barre de navigation redessinée : une pastille menthe glisse vers l'onglet choisi (immobile si les animations sont réduites sur le téléphone).
- Accueil : carte d'état vert forêt. Analyser : zone de saisie et bouton « Coller » restylés ; « Message / Lien / Capture » restent sur une ligne.
- Le serveur passe aussi en 1.6.0 (même numéro que l'app), sans autre changement.

## v1.5.2 — Délai mobile et explication
- L'app attend jusqu'à 75 s (au lieu de 30 s) : un serveur Render gratuit endormi met 50 s ou plus à se réveiller.
- L'explication par l'IA a toujours au moins 5 s, même après des vérifications de liens lentes.
- L'explication de secours répond aussi en français et en arabe, pas seulement en anglais.
- `render.yaml` : `DECISION_LANGUAGES=en,fr` (l'arabe n'est pas recommandé d'après les résultats d'entraînement).

## v1.5.1 — Version iOS
- Le workflow de publication construit aussi une version iOS non signée (`.ipa`), à côté de l'APK.

## v1.5 — Le modèle de décision parle aussi français
- Nouveau modèle de décision `v20261211-1155`, utilisé en **anglais et en français** (`DECISION_LANGUAGES=en,fr`). Sur les 1 611 messages de test : 98,0 % des arnaques reconnues, 0,8 % de fausses alertes ; en français 97,7 % / 0,5 %.
- Base d'entraînement : 1 683 SMS réels d'un membre de l'équipe (sauvegarde iPhone), masqués et relus un par un (1 639 légitimes, 2 arnaques ; les messages contenant des données personnelles sont exclus), et 92 exemples rédigés au style tunisien (fausses offres d'emploi, faux colis, faux conseiller bancaire…), utilisés seulement pour l'entraînement : le test ne contient que de vrais messages.
- `python -m phishguard_server.sms_review` : transforme les SMS d'un téléphone (sauvegarde iPhone, chiffrée ou non, ou export Android) en tableau à relire, avec l'expéditeur des services ; les personnes restent cachées.
- Les numéros écrits `216XXXXXXXX` (sans `+` ni `00`) sont maintenant masqués, dans l'app comme dans la base.
- L'entraînement tourne aussi sous Windows sur une carte NVIDIA locale (environ 10 minutes sur une RTX 4070).
- L'arabe reste traité par les règles seules : le modèle y reconnaît 88 % des arnaques mais avec 3,9 % de fausses alertes, au-dessus du seuil de 3 %.

## v1.4 — Deux LLM : un qui décide, un qui explique
- Serveur : un **LLM de décision** (Qwen2.5-0.5B affiné avec LoRA, servi par un Space Hugging Face) donne la probabilité qu'un message soit une arnaque. Les règles fixes gardent le dernier mot : il peut rendre un verdict plus sévère, jamais plus doux, et ne contredit jamais un lien sur liste noire. Sans lui, les règles décident seules, comme avant.
- Le LLM qui explique (Groq) ne change pas.
- Base d'entraînement dans Firestore : `training_examples` (messages masqués étiquetés, partition `train` / `test` fixe) et `model_versions`. `python -m phishguard_server.dataset` l'alimente et l'exporte ; les signalements approuvés y entrent aussi.
- Jeu de départ de 6 466 messages publics masqués et dédoublonnés (`training_seed.jsonl`), entraînement sur Colab (`training/`), API du modèle (`decision_space/`).
- Utilisation du modèle traçable : chaque verdict enregistré dans Firestore indique la règle qui a décidé et la probabilité donnée par le modèle ; `/stats` les compte ; le service du modèle affiche un tableau de bord d'utilisation en direct (appels, latence, GPU utilisé).
- Hébergement du modèle sans PC : Space Hugging Face ZeroGPU gratuit (`decision_space/zerogpu`, `DECISION_MODEL_API=gradio`) ou machine Oracle Cloud / Azure for Students avec HTTPS (`decision_space/deploy/oracle`). Sur un PC, le modèle utilise la carte NVIDIA s'il y en a une.
- Le journal du serveur indique pourquoi le modèle n'a pas été utilisé (injoignable, délai dépassé, erreur).
- README du dépôt réécrits en anglais (architecture, résultats, reproduction).
- Deux nouvelles règles affichées dans « Détails de l'analyse » : décidé par le modèle entraîné, ou modèle pas assez sûr pour dire « sûr ».

## v1.3 — Résultat plus court, PhishGuard apprend des arnaques passées
- L'écran de résultat ne montre plus que l'essentiel : le verdict (jauge, niveau, consigne) et ce qu'il faut faire, avec le contact officiel de la marque imitée.
- Tout le reste (résumé, règle qui a décidé, raisons et preuves, signes vérifiés, message analysé surligné) est sur un écran « Détails de l'analyse », ouvert par « Voir les détails ».
- Corrigé : après une première vérification, un nouveau message collé n'était plus analysé (le bouton « Vérifier » restait bloqué).
- Résultat : plus de conseil « signaler à l'ANCS » ni de carte vers www.ancs.tn ; seul le site officiel de la marque imitée est proposé.
- Serveur : un lien confirmé dangereux par Google Safe Browsing ou VirusTotal est retenu ; le même site est ensuite bloqué même si ces services ne répondent pas.
- Serveur : les arnaques signalées par les utilisateurs et approuvées par l'équipe (`python -m phishguard_server.review`) servent de référence ; un message presque identique est signalé.
- Trois nouvelles collections Firestore : `known_links`, `known_texts`, `scam_reviews`. Rien n'entre dans les textes connus sans relecture humaine.
- `evaluate --seed` mesure le gain avec des textes connus pris dans un autre jeu que celui mesuré.
- Le serveur prend le même numéro de version que l'app (1.3.0, visible sur `/health`).

## v1.2 — Refonte de l'interface
- Nouveau design system : palette navy / bleu, police Inter (Noto Sans Arabic pour l'arabe), rayons 8/12/16/24, une seule ombre de carte.
- Navigation à 5 onglets : Accueil, Analyser, Historique, Statistiques, Réglages.
- Accueil devenu tableau de bord : état de sécurité tiré de l'historique réel, bouton « Analyser un message », raccourcis texte / lien / capture, chiffres et dernières analyses.
- Onglet Analyser : le champ de saisie, avec un mode lien ; un texte partagé arrive ici.
- Statistiques (première version) : répartition des verdicts calculée sur les analyses gardées sur le téléphone.
- Onglet Analyser : trois façons d'analyser (message ou lien, capture d'écran, partage depuis une autre app), bouton Vérifier fixé au-dessus du clavier.
- Écran d'analyse honnête : seulement les étapes réelles (masquage sur le téléphone, vérification sur le serveur, verdict), un indicateur de balayage animé et le temps réellement écoulé, sans pourcentage inventé.
- Résultat : jauge circulaire du score de risque, en-tête du verdict repensé, contact officiel de la marque imitée dans sa propre carte (ouvrir / appeler / copier).
- Historique : nouvelles cartes avec le type de contenu (texte, lien, capture, partagé, sélectionné, enregistré sur le téléphone seulement), recherche aussi sur le type.
- Statistiques : anneau de répartition des verdicts, tendance sur 7 ou 30 jours, signes d'alerte les plus fréquents, types de contenu analysés ; tout est calculé sur l'historique du téléphone, avec les chiffres écrits à côté de chaque graphique.
- Réglages : même style que les autres onglets, icônes dans des pastilles, version réelle de l'app.
- Une seule ombre de carte dans toute l'app ; graphiques dessinés avec Flutter, sans nouvelle dépendance.
- L'app attend jusqu'à 30 secondes la réponse du serveur (réveil du serveur gratuit) et explique l'attente au-delà de 8 secondes.

## v1.1 — IA explicable et base Firebase
- Chaque verdict dit quelle règle fixe a décidé du niveau (« Comment le niveau a été décidé »).
- Panneau « Signes vérifiés » : les 12 signes d'alerte, trouvés ou non, avec leurs points dans le score, leur source, leur détail et une mention claire des contrôles impossibles.
- Le message vérifié surligne les passages qui ont déclenché un signe.
- Serveur : champs `decidedBy` et `indicators` ajoutés au contrat, construits à partir des contrôles seulement (jamais par l'IA) ; anciens verdicts toujours lisibles.
- Le serveur garde les statistiques des verdicts, les avis et les signalements dans Firestore (Firebase) au lieu de fichiers perdus à chaque redéploiement ; les fichiers restent utilisés sur un PC et dans les tests.
- L'app ne change pas : pas de compte, aucune clé Firebase dans l'APK, l'historique reste sur le téléphone.
- Règles Firestore « tout refusé sauf au serveur » (`firebase/firestore.rules`), guide `docs/FIREBASE.md`, `/health` indique le stockage utilisé.

## v1.0 — Version finale
- Nouvelle interface Flutter : Riverpod, GoRouter, Dio, Material 3, flutter_animate, traductions ARB (FR/EN/AR, arabe de droite à gauche).
- Thème clair et sombre, polices Readex Pro / IBM Plex Sans / Noto Sans Arabic intégrées, taille du texte, mode lecture facile.
- Premier lancement en 4 temps : écran d'accueil, présentation, promesses de confidentialité, langue (aperçu immédiat).
- Vérification en 4 étapes affichées ; verdicts reconnaissables à leur forme (octogone, losange, cercle) ; preuves dépliables ; contact officiel ouvrable.
- Historique : recherche, filtres par verdict, regroupement par jour ; effacement avec confirmation.
- Rien n'est analysé sans un appui sur « Vérifier » : un texte partagé attend dans le champ.
- Partage Android renforcé : un partage n'est jamais traité deux fois (retour depuis les apps récentes, même texte reçu deux fois), un partage sans texte est expliqué, un texte trop long est coupé à 5 000 caractères et un brouillon remplacé peut être rétabli (Annuler).
- Nouveau : sélectionner un texte dans n'importe quelle app → « Vérifier avec PhishGuard ».
- Un double appui sur « Vérifier » ne lance qu'une vérification.
- Tests JVM du traitement natif (`./gradlew :app:testDebugUnitTest`).
- Mêmes clés de stockage que v1.0 (consentement, langue, historique) : rien n'est perdu à la mise à jour.
- APK de production : signature avec la clé de l'équipe (`android/key.properties`), règles R8 pour ML Kit.
- Publication automatique : pousser une étiquette `v*` construit l'APK et le met sur la page *Releases* de GitHub.
- Serveur prêt à être mis en ligne : `server/Dockerfile` et `render.yaml` (Render, offre gratuite).
- Documentation finale (README, guide de mise en production `docs/RELEASE.md`).

## v0.6 — Avis et précision
- Noter un verdict (1 à 5 étoiles, commentaire) ou le signaler comme arnaque (SD6).
- Serveur : verdicts gardés sans le message, avis, signalements à relire, `GET /stats`.
- `python -m phishguard_server.evaluate` : précision, rappel et couverture sur un jeu étiqueté.
- Les vrais codes de banque (« ne le communiquez à personne ») ne sont plus signalés.

## v0.5 — Finitions de l'application
- Interface en français, arabe (de droite à gauche) et anglais.
- Premier lancement : promesses de confidentialité, accord, puis choix de la langue (SD4).
- Réglages : langue, effacer l'historique.
- Vérifier une capture d'écran : texte lu sur le téléphone, puis confirmé (SD3).
- L'explication suit la langue de l'application.

## v0.4 — Explication par l'IA
- L'IA (Groq ou Gemini, gratuits) écrit le résumé, les raisons et les conseils ; elle ne décide jamais du verdict.
- Analyse du texte seul, comparaison avec des arnaques connues, contacts officiels vérifiés.

## v0.3 — Analyse côté serveur
- Google Safe Browsing, VirusTotal, âge du domaine (RDAP), imitation de marques tunisiennes.
- Règles fixes de décision : un contrôle en échec ne donne jamais « sûr ».

## v0.2 — Parcours principal
- Écrans Accueil, Vérification, Résultat ; partage depuis WhatsApp / SMS ; masquage des numéros ; historique.

## v0.1 — Modèles partagés et serveur de base
- Contrat JSON commun à l'app et au serveur, squelette FastAPI, intégration continue.

## v0.0 — Dépôt
- Monodépôt `app/`, `server/`, `docs/`, modèles d'issues et de pull requests.
