// Direction of « Le trajet d'un message »: growth phases, camera, printed panels and callouts, the counter.
// Every value on screen comes from the live run in footage/ (FACTS.md).
import { clamp, lerp, seg, ss, eio, eo, back, hash } from '/core/lib.js';

const DUR = 60;
const W = v => v * 100;
const RED = '#E3002B';
export const FX = { masked: 1, signs: [6, 12], score: 100, date: '19/12/2026' };

// ------------------------------------------------------------------ printed photos of the real app
const IMG = {};
export const ASSETS = Promise.all(Object.entries({ msg: 'footage/02-message-saisi.png', res: 'footage/04-resultat-arnaque.png' }).map(([k, src]) =>
  new Promise((ok, ko) => { const i = new Image(); i.onload = () => { IMG[k] = i; ok(); }; i.onerror = () => ko(new Error('missing ' + src)); i.src = src; })));

function rt(c, R, id, s, x, y, size, a = 1, screen = false) {
  if (!R || !R.regW) return;
  const w = c.measureText(s).width, al = c.textAlign, x0 = al === 'center' ? x - w / 2 : al === 'right' ? x - w : x, y0 = y - size * .9, y1 = y + size * .25;
  if (screen) R.regS(id, s, x0, y0, x0 + w, y1, a); else R.regW(id, s, x0, y0, x0 + w, y1, a, 12);
}

// ------------------------------------------------------------------ growth phases
const P = (path, a, b, t0, t1, extra = {}) => ({ path, a, b, t0, t1, ...extra });
const PHASES = [
  P('R', 'SAI', 'EXT', 0, 0, { keys: [[4.6, 'SAI'], [5.2, 'SAI'], [7.0, 'MAS'], [9.4, 'DIO'], [14.8, 'API'], [17.0, 'GAR'], [19.4, 'EXT']] }),
  P('B', 'FB', 'VE', 21.4, 25.2),
  P('L', 'EXT', 'RG', 21.0, 29.3),
  P('D', 'EXT', 'RG', 21.2, 29.8),
  P('T', 'EXT', 'RG', 21.4, 30.2),
  P('M', 'EXT', 'RG', 21.6, 30.6),
  P('A', 'RG', 'HI', 0, 0, { keys: [[35.0, 'RG'], [37.0, 'EX'], [39.6, 'VE'], [42.6, 'JS'], [48.0, 'RS'], [49.4, 'HI']] }),
];

// ------------------------------------------------------------------ camera
let H = null;
const lz = (a, b, u) => Math.exp(lerp(Math.log(a), Math.log(b), u));
function mixCam(a, b, u) { return { x: lerp(a.x, b.x, u), y: lerp(a.y, b.y, u), z: lz(a.z, b.z, u), tilt: lerp(a.tilt, b.tilt, u), head: lerp(a.head, b.head, u), ap: lerp(a.ap || 0, b.ap || 0, u), far: lerp(a.far || 4, b.far || 4, u) }; }
function phaseTip(idx, t) { const o = H.PH[idx]; const s = o.t0 >= t ? o.s0 : o.t1 <= t ? o.s1 : lerp(o.s0, o.s1, clamp(o.f(t))); return H.pointAt(o.path, s); }
function smoothTip(idx, t, span = .5) { let x = 0, y = 0; for (let k = -4; k <= 4; k++) { const q = phaseTip(idx, t + k * span / 4); x += q[0]; y += q[1]; } return [x / 9, y / 9]; }
const OPEN = { x: -1050, y: -460, z: .9, tilt: 16, head: -6, ap: 8 };
const WIDE = { x: 560, y: 40, z: .62, tilt: 8, head: 0, ap: 3 };
const VERD = { x: 1120, y: -40, z: 1.25, tilt: 0, head: 0, ap: 0 };
const RES = { x: -1000, y: 760, z: 1.02, tilt: 6, head: 0, ap: 2 };
const END = { x: 180, y: 345, z: .345, tilt: 0, head: 0, ap: 0 };
function rideR(t) { const tp = smoothTip(0, t, .6); return { x: tp[0] + 150, y: tp[1] + 110, z: 1.6, tilt: 24, head: -6, ap: 16 }; }
function rideA(t) { const tp = smoothTip(6, t, .6); return { x: tp[0] - 60, y: tp[1] + 40, z: 1.45, tilt: 22, head: 4, ap: 14 }; }
function sweep(t) { const u = seg(t, 22.0, 29.2); return { x: lerp(250, 880, u), y: lerp(160, -60, u), z: .98, tilt: lerp(57, 62, u), head: lerp(26, -14, ss(u)), ap: 24, far: 9 }; }
function camera(t) {
  if (t < 4.6) return mixCam(OPEN, { ...OPEN, z: 1.0, x: -1080 }, ss(seg(t, 0, 4.6)));
  if (t < 11.6) { const r = rideR(Math.max(t, 5.4)); return t < 6.0 ? mixCam(camera(4.599), r, eio(seg(t, 4.6, 6.0))) : r; }
  if (t < 19.4) {
    const r = rideR(t), d = { x: -500, y: 40, z: 1.85, tilt: 58, head: -10, ap: 26 };
    return mixCam(r, d, ss(seg(t, 11.6, 12.3)) * (1 - ss(seg(t, 13.8, 14.6))));
  }
  if (t < 22.0) return mixCam(rideR(19.4), WIDE, eio(seg(t, 19.4, 21.6)));
  if (t < 29.2) { const s = sweep(t); return t < 23.2 ? mixCam(WIDE, s, eio(seg(t, 22.0, 23.2))) : s; }
  if (t < 35.0) return mixCam(sweep(29.2), VERD, eio(seg(t, 29.2, 30.0)));
  if (t < 45.8) { const r = rideA(Math.max(t, 35.6)); return t < 36.4 ? mixCam(VERD, r, eio(seg(t, 35.0, 36.4))) : r; }
  if (t < 48.4) {
    const r = rideA(t), d = { x: -500, y: 1190, z: 1.85, tilt: 58, head: 12, ap: 26 };
    return mixCam(r, d, ss(seg(t, 45.8, 46.5)) * (1 - ss(seg(t, 47.4, 48.2))));
  }
  if (t < 52.4) return mixCam(rideA(48.4), RES, eio(seg(t, 48.4, 49.8)));
  // rise over the whole map: a tilted pass that settles on a gentle top view
  const u = eio(seg(t, 52.4, 56.2)), m = { x: -300, y: 500, z: .52, tilt: 30, head: -8, ap: 8 };
  return u < .5 ? mixCam(RES, m, u * 2) : mixCam(m, END, u * 2 - 1);
}

// ------------------------------------------------------------------ the printed sheet
const SHEET = [-1540, -1130, 1900, 1820];
const REGIONS = [
  { x0: -15.0, y0: -7.8, x1: -6.6, y1: 15.4, name: 'TÉLÉPHONE · FLUTTER', bottom: true },
  { x0: -4.2, y0: -2.9, x1: 18.4, y1: 5.3, name: 'SERVEUR · FASTAPI' },
  { x0: 2.6, y0: -8.6, x1: 18.4, y1: -3.6, name: 'SERVICES EXTERNES' },
  { x0: 6.4, y0: 5.9, x1: 18.4, y1: 10.3, name: 'FIRESTORE' },
];
function photo(c, img, x0, y0, w, cap, K) {
  const { F, MUTED } = K, h = w * img.height / img.width;
  c.save(); c.shadowColor = 'rgba(0,0,0,.16)'; c.shadowBlur = 14; c.shadowOffsetY = 5; c.fillStyle = '#fbf9f4'; c.fillRect(x0 - 12, y0 - 12, w + 24, h + 24); c.restore();
  c.save(); c.globalAlpha = .96; c.drawImage(img, x0, y0, w, h); c.globalCompositeOperation = 'multiply'; c.fillStyle = 'rgba(242,238,229,.35)'; c.fillRect(x0, y0, w, h); c.restore();
  c.save(); c.fillStyle = MUTED; c.font = F(600, 19); c.textAlign = 'left'; c.textBaseline = 'alphabetic'; c.fillText(cap, x0, y0 + h + 40); c.restore();
}
function furniture(c, t, view, K) {
  const { F, INK, MUTED } = K;
  c.save(); c.textBaseline = 'alphabetic'; c.textAlign = 'left';
  for (const r of REGIONS) {
    c.fillStyle = 'rgba(27,28,30,.035)'; c.beginPath(); c.roundRect(W(r.x0), W(r.y0), W(r.x1 - r.x0), W(r.y1 - r.y0), 22); c.fill();
    c.strokeStyle = 'rgba(27,28,30,.28)'; c.lineWidth = 2; c.setLineDash([10, 8]); c.stroke(); c.setLineDash([]);
    const ly = r.bottom ? W(r.y1) - 30 : W(r.y0) + 46; c.fillStyle = MUTED; c.font = F(700, 26); c.fillText(r.name, W(r.x0) + 26, ly); rt(c, K, 'region-' + r.name, r.name, W(r.x0) + 26, ly, 26);
  }
  // cartouche: the map's name is the film's title
  c.fillStyle = INK; c.fillRect(-1460, -1060, 90, 10);
  c.font = F(800, 64); c.fillText('PhishGuard', -1460, -975); rt(c, K, 'cart-title', 'PhishGuard', -1460, -975, 64);
  c.font = F(600, 32); c.fillText("Le trajet d'un message", -1460, -930); rt(c, K, 'cart-sub', "Le trajet d'un message", -1460, -930, 32);
  c.font = F(500, 22); c.fillStyle = MUTED; c.fillText(`Analyse réelle du ${FX.date}`, -1460, -890); rt(c, K, 'cart-note', `Analyse réelle du ${FX.date}`, -1460, -890, 22);
  c.restore();
  if (IMG.msg) photo(c, IMG.msg, -1440, -800, 290, 'Capture réelle · message saisi', K);
  if (IMG.res) photo(c, IMG.res, -1170, 300, 300, 'Capture réelle · résultat', K);
  endBlock(c, t, K);
}
function endBlock(c, t, K) { const { F, INK, MUTED } = K;
  const a = seg(t, 53.2, 53.8); if (a <= 0) return;
  const x = 1130, y = 1250, k = t - 53.2;
  c.save(); c.globalAlpha = a; c.strokeStyle = INK; c.lineWidth = 3; c.strokeRect(x - 50, y - 70, 700, 470);
  const u = eo(clamp(k / .55)); c.lineCap = 'round'; c.strokeStyle = RED; c.lineWidth = 15; c.beginPath(); c.moveTo(x, y); c.lineTo(x + 200 * u, y); c.stroke();
  const r = back(seg(k, .5, .75), 3); if (r > 0) { c.save(); c.translate(x + 200, y); c.scale(r, r); c.beginPath(); c.arc(0, 0, 15, 0, 7); c.fillStyle = '#fff'; c.fill(); c.lineWidth = 6; c.strokeStyle = INK; c.stroke(); c.restore(); }
  c.textAlign = 'left'; c.textBaseline = 'alphabetic'; c.fillStyle = INK;
  c.font = F(800, 64); c.fillText('PhishGuard', x, y + 110); rt(c, K, 'end-title', 'PhishGuard', x, y + 110, 64, a);
  c.font = F(600, 34); c.fillText('Un message, un aller-retour', x, y + 160); rt(c, K, 'end-sub', 'Un message, un aller-retour', x, y + 160, 34, a);
  c.fillRect(x, y + 195, 120, 5);
  c.font = F(600, 26); c.fillText('Projet INDP2 · SUP\'COM · 2026/2027', x, y + 250); rt(c, K, 'end-proj', 'Projet INDP2 · SUP\'COM · 2026/2027', x, y + 250, 26, a);
  c.font = F(500, 22); c.fillStyle = MUTED;
  c.fillText('Ben Mimoun Rayen · Ben Tamarzizt Mahdi', x, y + 300); rt(c, K, 'end-team1', 'Ben Mimoun Rayen · Ben Tamarzizt Mahdi', x, y + 300, 22, a);
  c.fillText('Garma Nour El Houda · Touhami Ayoub', x, y + 334); rt(c, K, 'end-team2', 'Garma Nour El Houda · Touhami Ayoub', x, y + 334, 22, a);
  c.restore();
}
function riverLabels(c, t, view, { F }) {
  c.save(); c.fillStyle = '#5f88ad'; c.textBaseline = 'middle'; c.textAlign = 'center';
  for (const [x, y] of [[-5.0, -6.0], [-6.0, 13.8]]) { c.save(); c.translate(W(x), W(y)); c.rotate(-Math.PI / 2); c.font = F(700, 24); c.fillText('Internet', 0, -11); c.font = F(600, 18); c.fillText('HTTPS', 0, 13); c.restore(); }
  c.restore();
}

// ------------------------------------------------------------------ printed callouts
function callout(c, t, K, id, x, y, t0, t1, color, big, line1, line2, w = 760) {
  const { F, INK } = K;
  const a = seg(t, t0, t0 + .35) * (1 - seg(t, t1 - .35, t1)); if (a <= 0) return;
  const u = eo(seg(t, t0, t0 + .5)), ra = u > .99 ? a : 0;
  c.save(); c.globalAlpha = a; c.beginPath(); c.rect(x - 30, y - 110, (w + 60) * u + 10, 290); c.clip();
  c.fillStyle = 'rgba(244,240,231,.95)'; c.shadowColor = 'rgba(0,0,0,.16)'; c.shadowBlur = 16; c.shadowOffsetY = 5; c.beginPath(); c.roundRect(x - 22, y - 88, w + 44, 232, 10); c.fill(); c.shadowColor = 'transparent';
  c.fillStyle = color; c.fillRect(x, y - 64, 10, 188);
  c.textAlign = 'left'; c.textBaseline = 'alphabetic'; c.fillStyle = INK;
  c.font = F(800, 54); c.fillText(big, x + 30, y); rt(c, K, id + '-big', big, x + 30, y, 54, ra);
  c.font = F(700, 32); c.fillText(line1, x + 30, y + 56); rt(c, K, id + '-1', line1, x + 30, y + 56, 32, ra);
  c.font = F(500, 24); c.fillStyle = '#3d3a34'; c.fillText(line2, x + 30, y + 98); rt(c, K, id + '-2', line2, x + 30, y + 98, 24, ra);
  c.restore();
}
function annotations(c, t, view, K) {
  callout(c, t, K, 'mask', W(-10.6), W(1.55), 7.0, 11.4, RED, '22 456 789 → [PHONE]', 'Masqué avant de quitter le téléphone', 'Seul le texte masqué part vers le serveur', 640);
  callout(c, t, K, 'post', W(-3.8), W(1.9), 14.9, 19.6, RED, 'POST /analyse', 'Corps JSON : texte masqué, langue', 'Dio (Flutter) → FastAPI (Python)', 600);
  callout(c, t, K, 'rule', W(10.9), W(-2.1), 31.0, 35.0, RED, 'ARNAQUE', 'Règle : lien sosie sur un site à risque', "Le LLM peut durcir un verdict, jamais l'adoucir", 640);
  callout(c, t, K, 'ok', W(-1.4), W(13.4), 42.7, 46.0, '#1F64C8', '200 OK', 'Verdict, raisons et conseils en JSON', 'Le verdict est aussi enregistré dans Firestore', 640);
}
// the verdict interchange falls onto the paper; rings in the colours of the lines that met
const drops = { RG: true };
function dropRing(c, n, k2, { capsule, INK }) {
  if (k2 < 0) return;
  if (k2 < .9) { const v = k2 / .9; c.save(); c.globalAlpha *= (1 - v) * .75; c.lineWidth = 7; c.strokeStyle = INK; c.beginPath(); c.arc(n.cx, n.cy, 30 + 230 * eo(v), 0, 7); c.stroke();
    [['#0091A8', 1.1], ['#ED6F00', 1.25], ['#7B3FA0', 1.4], ['#2E9E44', 1.55]].forEach(([col, k]) => { c.lineWidth = 5; c.strokeStyle = col; c.beginPath(); c.arc(n.cx, n.cy, 22 + 170 * eo(clamp(v * k)), 0, 7); c.stroke(); }); c.restore(); }
  capsule(c, n, 1 + .18 * Math.exp(-k2 * 14) * Math.cos(k2 * 40), 7);
}

// ------------------------------------------------------------------ trains (requests) on finished track
function trains(c, t, { PATHS, train }) {
  const run = seg(t, 53.0, 53.8); if (run <= 0) return;
  for (const path of Object.values(PATHS)) {
    const n = Math.max(1, Math.floor(path.total / 420)), gap = path.total / n, v = 190;
    for (let k = 0; k < n; k++) { let s = (k * gap + hash(path.total + k) * gap + (t - 53) * v) % path.total; if (s < 30 || s > path.total - 30) continue; train(c, path, s, path.color, run, path.line === 'B' ? .8 : 1); }
  }
}

// ------------------------------------------------------------------ the counter (screen space)
function drum(c, x, y, w, h, d, F, blur) {
  c.save(); c.beginPath(); c.roundRect(x, y, w, h, 5); c.clip();
  const g = c.createLinearGradient(0, y, 0, y + h); g.addColorStop(0, '#9c968a'); g.addColorStop(.18, '#efe9dc'); g.addColorStop(.5, '#faf6ee'); g.addColorStop(.82, '#efe9dc'); g.addColorStop(1, '#9c968a');
  c.fillStyle = g; c.fillRect(x, y, w, h);
  c.font = F(800, h * .7); c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillStyle = '#1b1c1e';
  const f = d - Math.floor(d), base = Math.floor(d), n = blur > 0 ? 7 : 1;
  for (let k = 0; k < n; k++) { const off = n > 1 ? (k / (n - 1) - .5) * blur * h * .9 : 0; c.globalAlpha = n > 1 ? .26 : 1;
    for (const dd of [-1, 0, 1, 2]) c.fillText(String(((base + dd) % 10 + 10) % 10), x + w / 2, y + h / 2 + (dd - f) * h + 2 + off); }
  c.globalAlpha = 1;
  const sh = c.createLinearGradient(0, y, 0, y + h); sh.addColorStop(0, 'rgba(0,0,0,.35)'); sh.addColorStop(.25, 'rgba(0,0,0,0)'); sh.addColorStop(.75, 'rgba(0,0,0,0)'); sh.addColorStop(1, 'rgba(0,0,0,.35)'); c.fillStyle = sh; c.fillRect(x, y, w, h);
  c.restore();
}
// each row appears spinning (unreadable) and lands only on its sourced value
const ROWS = [
  { label: 'Numéros masqués', unit: '', value: String(FX.masked), land: 7.0 },
  { label: "Signes d'alerte", unit: `sur ${FX.signs[1]}`, value: String(FX.signs[0]), land: 48.8 },
  { label: 'Score de risque', unit: 'sur 100', value: String(FX.score), land: 50.4 },
];
function counter(c, t, F, R) {
  const vis = seg(t, 6.2, 6.6) * (1 - seg(t, 52.4, 52.8)); if (vis <= 0) return;
  const shown = ROWS.filter(r => t > r.land - .9);
  const x = 46 - 30 * (1 - eo(vis)), y = 40, w = 600, rh = 86, h = 26 + shown.length * rh;
  c.save(); c.globalAlpha = vis;
  c.shadowColor = 'rgba(0,0,0,.35)'; c.shadowBlur = 18; c.shadowOffsetY = 6;
  c.beginPath(); c.roundRect(x, y, w, h, 14); const pg = c.createLinearGradient(0, y, 0, y + h); pg.addColorStop(0, '#2a2d31'); pg.addColorStop(1, '#17191c'); c.fillStyle = pg; c.fill();
  c.shadowColor = 'transparent'; c.lineWidth = 1.5; c.strokeStyle = 'rgba(255,255,255,.12)'; c.stroke();
  for (const [sx, sy] of [[x + 12, y + 12], [x + w - 12, y + 12], [x + 12, y + h - 12], [x + w - 12, y + h - 12]]) { c.beginPath(); c.arc(sx, sy, 3.2, 0, 7); c.fillStyle = '#8b8577'; c.fill(); }
  shown.forEach((r, i) => {
    const ry = y + 18 + i * rh, ra = seg(t, r.land - .9, r.land - .6);
    c.globalAlpha = vis * ra;
    c.fillStyle = '#efe8d8'; c.textAlign = 'left'; c.textBaseline = 'alphabetic'; c.font = F(700, 26); c.fillText(r.label, x + 26, ry + 44); rt(c, R, 'odo-' + i, r.label, x + 26, ry + 44, 26, vis * ra, true);
    const nd = 3, uw = r.unit ? 96 : 0, vx0 = x + w - 26 - nd * 42 - uw, rem = r.land - t;
    for (let k = 0; k < nd; k++) {
      const ch = r.value.padStart(nd, ' ')[k], target = ch === ' ' ? 0 : +ch;
      const spin = rem > 0 ? (target - rem * [9, 17, 26][k]) : target, blur = rem > 0 ? clamp(rem * 3) : 0;
      if (ch === ' ' && rem <= 0) continue;
      drum(c, vx0 + k * 42, ry + 6, 38, 60, ((spin % 10) + 10) % 10, F, blur);
    }
    if (rem <= 0 && R && R.regS) R.regS('odo-' + i + '-v', r.value, vx0, ry + 6, vx0 + nd * 42, ry + 66, vis);
    if (r.unit) { c.fillStyle = '#efe8d8'; c.font = F(600, 20); c.textAlign = 'left'; c.fillText(r.unit, vx0 + nd * 42 + 10, ry + 44); rt(c, R, 'odo-' + i + '-u', r.unit, vx0 + nd * 42 + 10, ry + 44, 20, vis * ra, true); }
  });
  c.restore();
}
function overlay(c, t, O) { counter(c, t, O.F, O); }

// ------------------------------------------------------------------ labels per shot
const OPEN_L = ['SAI'], RIDE_L = ['SAI', 'MAS', 'DIO', 'API', 'GAR', 'EXT'];
const VERD_L = ['RG', 'VT', 'ZG', 'SO', 'KS', 'EX'];
const RET_L = ['RG', 'EX', 'VE', 'JS', 'RS', 'HI', 'FB', 'LR', 'KS'];
const RES_L = ['RS', 'HI', 'JS'];
function labelOnly(t) {
  if (t < 4.6) return OPEN_L; if (t < 19.6) return RIDE_L; if (t < 22.0) return ['API', 'EXT', 'RG'];
  if (t < 29.2) return ['SB', 'VT', 'QW', 'ZG', 'RD', 'SO', 'SI', 'KS', 'EXT'];
  if (t < 35.0) return VERD_L; if (t < 48.4) return RET_L; if (t < 52.4) return RES_L;
  return ['SAI', 'API', 'EXT', 'RG', 'RS'];
}
function forceLabel(n, t) { const L = labelOnly(t); return L.includes(n.id) && t < 52.4 ? 1 : 0; }

const CUES = [
  { t: 4.6, type: 'start' }, { t: 7.0, type: 'mask' }, { t: 12.0, type: 'dive' }, { t: 14.8, type: 'post' }, { t: 19.4, type: 'extract' },
  { t: 21.0, type: 'fanout' }, { t: 29.8, type: 'verdict' }, { t: 35.0, type: 'reply' }, { t: 39.6, type: 'store' }, { t: 46.2, type: 'dive' },
  { t: 48.0, type: 'result' }, { t: 52.4, type: 'rise' }, { t: 53.2, type: 'end' },
];

export const DATA = {
  DUR, SHEET, PHASES, camera, furniture, riverLabels, annotations, overlay, trains, drops, dropRing,
  labelOnly, forceLabel, noRoundel: ['R', 'L', 'M', 'D', 'T', 'B', 'A'],
  hubLabelScale: z => clamp(Math.pow(.85 / z, .6), 1, 1.75),
  LABEL_PREF: { SAI: 's', EXT: 'n', RG: 'ne', API: 'n', RS: 's', HI: 's', VE: 'e', KS: 'sw', JS: 's', EX: 'se' },
  cues: CUES,
  init(h) { H = h; },
};
