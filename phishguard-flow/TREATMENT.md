# PhishGuard: le trajet d'un message (Transit Map)

About 60 s, 1920×1080, 30 fps, **silent** (narrated live during the demo video call), on-screen text in French only.
Played in part ④ of the demo video: "Mise en évidence des mécanismes de communication entre le frontend et le backend".

## Brief

- Topic: one real message's round trip through PhishGuard, from the phone to the server, the external services and the Firestore database, then back.
- The flow follows the code: `app/lib/core/services/api_client.dart` (Dio `POST /analyse`) → `server/phishguard_server/main.py` → `analysis/pipeline.py`. Real values come from a live run on 19 Dec 2026 (`footage/`, `FACTS.md`).
- No voice, no music, no subtitles (requested): a team member narrates live over it. Steps 4–7 of the sound workflow are dropped.
- Material: the team's own app screenshots (`footage/`), printed on the sheet as photos.

## Three structures

1. **A single journey (chosen).** The message is the pen tip: it starts at the phone, crosses the "Internet" river by tunnel, splits into four parallel checks, comes back together at the safety rules, writes to Firestore and returns to the phone. The network ends up drawn by the request itself, which is exactly what the jury must see: who calls whom, in what order.
2. *Finished map first, then rewind.* A low sweep over the complete architecture, then back to the first stop. Strong opening, but the narrator would have to explain everything twice.
3. *Two networks compared* (with and without the decision LLM). Interesting for the AI segment, not for the front ↔ back communication this film serves.

Opening: a tight shot of the printed screenshot of the typed message, the pen tip waiting on "Saisie". Ending: the camera rises until the whole network and the sheet's edge show, with the team printed in the cartouche.

## Logline and arc

A suspicious SMS travels from the phone through the server and its checks and comes back as a verdict: the architecture drawn by one request.

- Setup: the phone, the masking (a number disappears before anything leaves).
- Turn: four lines leave the clue extraction at once, then fall together into the safety rules (the native move: the interchange that falls).
- Ending: the verdict line crosses the river back to the phone; the terminus lands on "Arnaque · 100".

## Map design

Regions printed as pale bands (the domains): **Téléphone · Flutter** (west), **Serveur · FastAPI** (centre), **Services externes** (north), **Firestore** (south). Water: the **Internet (HTTPS)** river runs north–south between the phone and the server; both crossings are tunnels.

| Line | Colour | Stations |
|---|---|---|
| Requête (accent) | red | Saisie · Masquage · Envoi Dio · (tunnel) · POST /analyse · Garde anti-injection · Extraction des indices |
| Liens | teal | Extraction · Safe Browsing · VirusTotal · link_reputation · Règles |
| Domaine | orange | Extraction · Âge RDAP · Sosies de marque · Règles |
| Texte | violet | Extraction · Signaux du texte · known_scams · Règles |
| LLM de décision | green | Extraction · Qwen2.5 + LoRA · ZeroGPU · Règles |
| Réponse | ochre | Règles · LLM d'explication (Groq) · verdicts · Réponse JSON · (tunnel) · Écran résultat |
| Firestore (thin) | navy-grey | known_scams · link_reputation · verdicts · feedback |

Interchanges: Extraction, Règles (major, falls), link_reputation, known_scams, verdicts. 22 named stations, 7 lines.

Counter (top-left), values only from the real run: Numéros masqués **1**, Signes d'alerte **6 / 12**, Score de risque **100**.

## Benchmark

- Learn: airport and transit wayfinding diagrams (strict octilinear grid, one accent colour); the "follow one request" sequence diagrams of good API docs (time order made spatial).
- Don't take: any operator's layout, typeface, line bullets or naming.

## Shot list

| # | Time | Framing / camera | Why |
|---|---|---|---|
| 1 | 0–5 | Close, tilt 20°, on the printed screenshot and "Saisie"; cartouche in the corner | Starts on the real app; the title is printed on the map |
| 2 | 5–12 | Ride the red tip, tilt 22°: Saisie → Masquage (counter lands 1) → Envoi Dio | Building, one step at a time |
| 3 | 12–16 | Drop low (tilt 58°) as the line dives under the Internet river | The network crossing is the threshold |
| 4 | 16–21 | Ride on: POST /analyse → Garde → Extraction (interchange) | Inside the server |
| 5 | 21–31 | Pull back with level-of-detail, then low oblique sweep as four tips run in parallel | Four checks at once, the busiest moment |
| 6 | 31–37 | Locked top view on Règles; the major interchange falls; callout | The verdict is decided here |
| 7 | 37–47 | Ride the ochre tip: Groq → verdicts (interchange with Firestore) → Réponse JSON → tunnel back | The answer and the write to the database |
| 8 | 47–52 | Push in on Écran résultat; terminus ring; printed screenshot "Arnaque 100"; counter lands 6/12 then 100 | The result the user sees |
| 9 | 52–60 | Rise until the sheet edge and table show; whole network; end title in the cartouche | The whole architecture, one object |

## Beat sheet (seconds)

0 sheet and photo · 2 cartouche readable · 5 red tip starts · 7 Masquage pops, counter 1 · 10 Envoi Dio · 12–16 tunnel under Internet · 16 POST /analyse · 18 Garde · 20 Extraction capsule · 22 four tips leave · 26 Safe Browsing / RDAP / Signaux / Qwen · 28 link_reputation and known_scams become interchanges · 31 all four reach Règles · 32 Règles falls · 33–37 callout "Le LLM durcit, jamais n'adoucit" · 38 Groq · 41 verdicts · 43 Réponse JSON · 44–46 tunnel back · 47 Écran résultat terminus · 48 counter 6/12 · 50 counter 100 · 52 rise · 56–60 hold the whole map.

## Sound

None: silent by request. The film keeps its `EV` cues so a score could be added later.

## Titles

All type is printed on the sheet (Inter, French only): cartouche "PhishGuard / Le trajet d'un message" with the note "Analyse réelle du 19/12/2026"; at the end the cartouche note becomes the team line.
