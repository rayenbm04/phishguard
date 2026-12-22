// PhishGuard's request path drawn as a transit network on an octilinear grid (0/45/90 degrees).
// A topic drawn as a network (STYLE.md §11): lines are parts of the real code path, stations are real steps,
// Firestore collections and external services. Units: G = 1 grid step = 100 world units; x east, y south.
// Station: [x, y, name, detail, tier]; tier 1 hub, 2 interchange, 3 named stop.
(function () {
const G = 100;
const ST = {
  // ---- phone (Flutter)
  SAI: [-13.2, 0, 'Saisie', 'écran Analyser', 1],
  MAS: [-10.8, 0, 'Masquage', 'sur le téléphone', 3],
  DIO: [-8.4, 0, 'Envoi', 'Dio · HTTPS', 3],
  RS: [-10.0, 11.6, 'Écran résultat', 'Arnaque · 100 / 100', 1],
  HI: [-13.2, 11.6, 'Historique', 'gardé sur le téléphone', 3],
  // ---- server (FastAPI)
  API: [-3.0, 0, 'POST /analyse', 'FastAPI', 1],
  GAR: [-1.0, 0, 'Garde', 'anti-injection', 3],
  EXT: [1.2, 0, 'Extraction', 'liens · domaines · texte', 1],
  RD: [4.2, 4.4, 'Âge du domaine', 'RDAP', 3],
  SO: [6.6, 4.4, 'Sosies de marque', 'marques connues', 3],
  SI: [5.0, 6.6, 'Signaux du texte', 'urgence · paiement', 3],
  RG: [10.0, 0, 'Règles de sécurité', 'niveau final', 1],
  JS: [6.0, 11.6, 'Réponse JSON', '200 OK', 3],
  // ---- external services
  SB: [4.2, -4.4, 'Safe Browsing', 'Google', 3],
  VT: [6.6, -4.4, 'VirusTotal', 'réputation des liens', 3],
  QW: [5.0, -6.6, 'LLM de décision', 'Qwen2.5 + LoRA', 3],
  ZG: [7.4, -6.6, 'ZeroGPU', 'Hugging Face', 3],
  EX: [12.8, 0, "LLM d'explication", 'Groq · gpt-oss-120b', 3],
  // ---- Firestore
  KS: [7.4, 6.6, 'known_scams', 'arnaques connues', 2],
  LR: [9.4, 9.4, 'link_reputation', 'liens confirmés', 3],
  FB: [11.8, 9.4, 'feedback', 'signalements', 3],
  VE: [12.8, 6.6, 'verdicts', 'sans le message', 2],
};

const LINES = [
  { id: 'R', name: 'Requête', color: '#E3002B', route: ['SAI', 'MAS', 'DIO', 'API', 'GAR', 'EXT'] },
  { id: 'L', name: 'Liens', color: '#0091A8', route: ['EXT', '/', 'SB', 'VT', 'RG'] },
  { id: 'M', name: 'LLM de décision', color: '#2E9E44', route: ['EXT', 'QW', 'ZG', [10.0, -6.6], 'RG'] },
  { id: 'D', name: 'Domaine', color: '#ED6F00', route: ['EXT', '/', 'RD', 'SO', 'RG'] },
  { id: 'T', name: 'Texte', color: '#7B3FA0', route: ['EXT', ['SI', 0, -0.1], ['KS', 0, -0.1], [10.0, 6.5], 'RG'] },
  { id: 'B', name: 'Firestore', mode: 'light', ink: true, color: '#E2A200', route: ['FB', 'LR', [7.4, 9.4], ['KS', 0, 0.1], [10.0, 6.7], ['VE', 0, 0.1]] },
  { id: 'A', name: 'Réponse', color: '#1F64C8', route: ['RG', 'EX', 'VE', [12.8, 11.6], 'JS', 'RS', 'HI'] },
];

// the network between phone and server: one river, both crossings run under it
const RIVER = [[-5.0, -11.4], [-5.0, 5.0], [-6.0, 6.0], [-6.0, 16.2]];
const WATER = [{ id: 'internet', line: RIVER, outer: 0.84, inner: 0.78, tunnel: true }];

function pt(it) {
  if (typeof it === 'string') { const s = ST[it]; if (!s) throw new Error('no station ' + it); return [s[0], s[1]]; }
  if (typeof it[0] === 'string') { const s = ST[it[0]]; if (!s) throw new Error('no station ' + it[0]); return [s[0] + it[1], s[1] + it[2]]; }
  return [it[0], it[1]];
}
const sid = it => typeof it === 'string' ? it : (typeof it[0] === 'string' ? it[0] : null);
// octilinear expansion (as in the style's engine): straight first then diagonal, or diagonal first after '/'
function expand(route) {
  const out = [], ids = []; let diagFirst = false;
  for (const it of route) {
    if (it === '/') { diagFirst = true; continue; }
    const p = pt(it);
    if (out.length) {
      const a = out[out.length - 1], dx = p[0] - a[0], dy = p[1] - a[1], ax = Math.abs(dx), ay = Math.abs(dy);
      if (ax > 1e-6 && ay > 1e-6 && Math.abs(ax - ay) > 1e-6) {
        const d = Math.min(ax, ay), sx = Math.sign(dx), sy = Math.sign(dy);
        const bend = diagFirst ? [a[0] + sx * d, a[1] + sy * d] : [p[0] - sx * d, p[1] - sy * d];
        out.push(bend); ids.push(null);
      }
    }
    out.push(p); ids.push(sid(it)); diagFirst = false;
  }
  return { pts: out, ids };
}
window.NET = { G, ST, LINES, WATER, LINKS: [], pt, sid, expand };
})();
