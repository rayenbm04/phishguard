# Contrat JSON entre l'app et le serveur

Ces exemples sont lus par les tests des deux côtés (`server/tests/test_contract.py` et
`app/test/models_contract_test.dart`). Si un champ change, modifier l'exemple ici,
puis les modèles Python et Dart : les deux CI doivent rester vertes.

## Explicabilité (v1.1, champs optionnels)

`Verdict` porte deux champs ajoutés sans rien casser : une app plus ancienne les ignore,
et un verdict enregistré avant v1.1 se lit toujours (champs absents = vides).

- `decidedBy` : la règle fixe qui a donné le niveau (`BLACKLISTED_LINK`, `LOOKALIKE_ON_RISKY_SITE`,
  `HIGH_SCORE`, `MEDIUM_SCORE`, `HIDDEN_INSTRUCTIONS`, `CHECK_FAILED`, `NO_LINK_WITH_SIGNS`,
  `NO_WARNING_SIGN`, et depuis le LLM de décision `DECISION_MODEL`, `MODEL_NOT_SURE`).
  Une app qui ne connaît pas une règle n'affiche simplement pas la ligne « décidé par ».
- `indicators` : chaque signe d'alerte vérifié (12, voir `server/phishguard_server/analysis/indicators.py`),
  avec `status` (`DETECTED`, `NOT_DETECTED`, `UNAVAILABLE`, `NOT_APPLICABLE`), `severity`,
  `points` ajoutés au score, `source`, `detail` et `matches` : les passages exacts du message
  à surligner. Construits à partir des contrôles uniquement, jamais par l'IA.
