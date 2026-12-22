// Makes the game's sound effects as WAV files (no outside audio used).
// Run: node tool/make_sfx.js
const fs = require('fs'), path = require('path');
const SR = 22050, out = path.join(__dirname, '..', 'assets', 'sfx');
fs.mkdirSync(out, { recursive: true });

function render(dur, fn) {
  const n = Math.floor(SR * dur), a = new Float32Array(n);
  fn(a, n);
  let peak = 0; for (const v of a) peak = Math.max(peak, Math.abs(v));
  const g = peak > 0 ? 0.9 / peak : 1;
  const buf = Buffer.alloc(44 + n * 2);
  buf.write('RIFF', 0); buf.writeUInt32LE(36 + n * 2, 4); buf.write('WAVE', 8);
  buf.write('fmt ', 12); buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(1, 22);
  buf.writeUInt32LE(SR, 24); buf.writeUInt32LE(SR * 2, 28); buf.writeUInt16LE(2, 32); buf.writeUInt16LE(16, 34);
  buf.write('data', 36); buf.writeUInt32LE(n * 2, 40);
  for (let i = 0; i < n; i++) buf.writeInt16LE(Math.round(Math.max(-1, Math.min(1, a[i] * g)) * 32767), 44 + i * 2);
  return buf;
}
const env = (t, a, d) => (t < a ? t / a : Math.exp(-(t - a) / d));
const osc = {
  sine: p => Math.sin(2 * Math.PI * p),
  square: p => (p % 1 < 0.5 ? 1 : -1),
  tri: p => 1 - 4 * Math.abs((p % 1) - 0.5),
  saw: p => 2 * (p % 1) - 1,
};
function tone(a, f, start, dur, type, vol) {
  const s = Math.floor(start * SR), e = Math.min(a.length, Math.floor((start + dur) * SR));
  for (let i = s; i < e; i++) { const t = (i - s) / SR; a[i] += osc[type](f * t) * vol * env(t, 0.01, dur / 4); }
}
function noise(a, start, dur, vol, lp0, lp1) {
  const s = Math.floor(start * SR), e = Math.min(a.length, Math.floor((start + dur) * SR));
  let y = 0;
  for (let i = s; i < e; i++) {
    const t = (i - s) / SR, k = lp0 + (lp1 - lp0) * (t / dur);
    y += k * ((Math.random() * 2 - 1) - y);
    a[i] += y * vol * env(t, 0.005, dur / 3);
  }
}
const sounds = {
  go: [0.5, a => { noise(a, 0, 0.5, 1, 0.05, 0.5); tone(a, 140, 0, 0.3, 'saw', 0.25); }],
  crash: [0.6, a => { noise(a, 0, 0.35, 1.2, 0.6, 0.1); tone(a, 85, 0, 0.3, 'sine', 0.9); tone(a, 370, 0.12, 0.32, 'square', 0.18); tone(a, 466, 0.12, 0.32, 'square', 0.18); }],
  win: [0.9, a => [523, 659, 784, 1047].forEach((f, i) => tone(a, f, i * 0.11, 0.4, 'tri', 0.5))],
  lose: [1.0, a => [392, 330, 262].forEach((f, i) => tone(a, f, i * 0.18, 0.45, 'tri', 0.5))],
  coin: [0.3, a => { tone(a, 988, 0, 0.09, 'square', 0.3); tone(a, 1319, 0.07, 0.18, 'square', 0.3); }],
};
for (const [name, [dur, fn]] of Object.entries(sounds)) {
  fs.writeFileSync(path.join(out, name + '.wav'), render(dur, fn));
  console.log('wrote', name + '.wav');
}
