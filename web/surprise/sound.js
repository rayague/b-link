// Boîte à musique et ambiance, entièrement synthétisées : rien à télécharger.
let audio = null, master = null, wet = null, muted = false;
export const isMuted = () => muted;
export const context = () => audio;
export function start() {
  const Ctx = window.AudioContext || window.webkitAudioContext;
  if (audio) { audio.resume?.(); return true; }
  if (!Ctx) return false;
  try {
    audio = new Ctx(); master = audio.createGain(); master.gain.value = muted ? 0 : 0.55;
    const limit = audio.createDynamicsCompressor(); master.connect(limit).connect(audio.destination);
    // Réverbération : un grand espace, de nuit.
    const n = Math.floor(audio.sampleRate * 2.6), ir = audio.createBuffer(2, n, audio.sampleRate);
    for (let c = 0; c < 2; c++) { const d = ir.getChannelData(c); for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 3.2); }
    const conv = audio.createConvolver(); conv.buffer = ir; wet = audio.createGain(); wet.gain.value = 0.34; wet.connect(conv).connect(master);
    return true;
  } catch (_) { audio = null; return false; }
}
export function mute(v) { muted = v; if (master) master.gain.setTargetAtTime(v ? 0 : 0.55, audio.currentTime, 0.05); }
export function pause(v) { if (audio) v ? audio.suspend?.() : audio.resume?.(); }
const out = (node) => { node.connect(master); node.connect(wet); };
function bell(freq, at, length, gain) {
  for (const [ratio, level] of [[1, 1], [2, 0.32], [3.01, 0.12], [5.4, 0.04]]) {
    const o = audio.createOscillator(), g = audio.createGain(); o.frequency.value = freq * ratio;
    g.gain.setValueAtTime(0.0001, at); g.gain.exponentialRampToValueAtTime(gain * level, at + 0.008); g.gain.exponentialRampToValueAtTime(0.0001, at + length / ratio + 0.6);
    o.connect(g); out(g); o.start(at); o.stop(at + length + 0.8);
  }
}
function noise(length, from, to, gain, delay = 0) {
  if (!audio || muted) return;
  const at = audio.currentTime + delay, n = Math.floor(audio.sampleRate * length), buf = audio.createBuffer(1, n, audio.sampleRate), d = buf.getChannelData(0);
  for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 1.6);
  const s = audio.createBufferSource(), f = audio.createBiquadFilter(), g = audio.createGain(); s.buffer = buf; f.type = 'bandpass'; f.Q.value = 0.7;
  f.frequency.setValueAtTime(from, at); f.frequency.exponentialRampToValueAtTime(to, at + length); g.gain.value = gain; s.connect(f).connect(g); out(g); s.start(at);
}
const NOTE = (n) => 523.25 * Math.pow(2, n / 12);
export const chime = (notes, gap = 0.09, gain = 0.13) => { if (audio) notes.forEach((n, i) => bell(NOTE(n), audio.currentTime + i * gap, 0.5, gain)); };
export const open = () => { chime([-12, -5, 0, 4, 7, 12, 16, 19], 0.075); noise(1.6, 300, 2600, 0.35); };
export const puff = () => noise(0.24, 1400, 300, 0.7);
export const boom = (delay) => { noise(0.9, 170, 45, 0.9, delay); noise(0.8, 5200, 2400, 0.07, delay + 0.12); };
export const verse = (i) => chime([[0, 7], [4, 12], [-3, 9], [2, 11]][i % 4], 0.14, 0.05);
// « Happy Birthday to You » (domaine public) : demi-tons depuis le do 5.
const SONG = [[-5, .75], [-5, .25], [-3, 1], [-5, 1], [0, 1], [-1, 2], [-5, .75], [-5, .25], [-3, 1], [-5, 1], [2, 1], [0, 2],
  [-5, .75], [-5, .25], [7, 1], [4, 1], [0, 1], [-1, 1], [-3, 2], [5, .75], [5, .25], [4, 1], [0, 1], [2, 1], [0, 3]];
const BASS = [[-24, 3], [-29, 3], [-29, 3], [-24, 3], [-24, 3], [-19, 3], [-22, 1.5], [-29, 1.5], [-24, 3]];
export function song() {
  if (!audio) return; const beat = 0.48; let at = audio.currentTime + 0.4;
  let b = at + beat; for (const [n, l] of BASS) { bell(NOTE(n + 12), b, l * beat, 0.07); bell(NOTE(n + 19), b + beat, beat, 0.035); b += l * beat; }
  for (const [n, l] of SONG) { bell(NOTE(n), at, l * beat, 0.19); at += l * beat; }
}
