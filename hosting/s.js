// Surprise d'anniversaire : cadeau -> gâteau et bougies -> fête.
// Tout est dans le lien (après « # », jamais transmis au serveur).
(function () {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const body = document.body;
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;

  // ---------- Contenu du lien ----------
  // Lu comme du texte simple, borné : un lien trafiqué ne peut ni injecter
  // de code ni afficher une page entière.
  const clean = (v, max) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
  function read() {
    try {
      const raw = location.hash.slice(1).replace(/-/g, '+').replace(/_/g, '/');
      const bytes = Uint8Array.from(atob(raw), (c) => c.charCodeAt(0));
      const d = JSON.parse(new TextDecoder().decode(bytes));
      const to = clean(d.t, 60), message = clean(d.m, 900);
      if (!to || !message) return null;
      return {
        to, message, from: clean(d.f, 60),
        mood: ['romantic', 'family', 'friends'].includes(d.k) ? d.k : 'classic',
        lang: d.l === 'en' ? 'en' : 'fr',
      };
    } catch (_) { return null; }
  }
  addEventListener('hashchange', () => location.reload()); // autre surprise, même onglet
  const gift = read();
  const lang = gift ? gift.lang : (navigator.language || 'fr').startsWith('fr') ? 'fr' : 'en';
  const T = {
    fr: {
      title: "Une surprise t'attend 🎁", from: (f, t) => f ? `${t}, ${f} a pensé à toi` : `${t}, quelqu'un a pensé à toi`,
      open: 'Touche le cadeau', wish: 'Fais un vœu…', blow: 'puis passe le doigt sur les bougies pour les souffler',
      mic: '🎤 Souffler pour de vrai', listening: '🎤 Souffle !', denied: 'Micro indisponible : passe le doigt sur les flammes',
      happy: 'Joyeux anniversaire', replay: 'Revoir la surprise', cta: ['Et toi, tu penses aux tiens ?', "B-Link te rappelle chaque anniversaire et t'aide à trouver les mots."],
      broken: 'Cette surprise est incomplète', brokenHint: "Le lien a été coupé en route. Demande à la personne de te le renvoyer.", sound: 'Son',
    },
    en: {
      title: 'A surprise is waiting 🎁', from: (f, t) => f ? `${t}, ${f} was thinking of you` : `${t}, someone was thinking of you`,
      open: 'Tap the gift', wish: 'Make a wish…', blow: 'then swipe over the candles to blow them out',
      mic: '🎤 Blow for real', listening: '🎤 Blow!', denied: 'No microphone: swipe over the flames',
      happy: 'Happy birthday', replay: 'Watch it again', cta: ['What about the people you love?', 'B-Link reminds you of every birthday and helps you find the words.'],
      broken: 'This surprise is incomplete', brokenHint: 'The link was cut along the way. Ask the sender to share it again.', sound: 'Sound',
    },
  }[lang];
  document.documentElement.lang = lang;
  document.title = T.title;

  if (!gift) {
    $('from').textContent = T.broken;
    $('open').hidden = true;
    $('open-hint').textContent = T.brokenHint;
  } else {
    body.dataset.mood = gift.mood;
    $('from').textContent = T.from(gift.from, gift.to);
    $('open').setAttribute('aria-label', T.open);
    $('open-hint').textContent = T.open;
    $('wish').textContent = T.wish;
    $('blow-hint').textContent = T.blow;
    $('mic').textContent = T.mic;
    $('message').textContent = gift.message;
    $('signature').textContent = gift.from ? `— ${gift.from}` : '';
    $('replay').textContent = T.replay;
    $('cta').firstElementChild.textContent = T.cta[0];
    $('cta').lastElementChild.textContent = T.cta[1];
    $('sound').setAttribute('aria-label', T.sound);
  }

  // ---------- Son : boîte à musique synthétisée ----------
  let audio = null, muted = false, master = null;
  function startAudio() {
    const Ctx = window.AudioContext || window.webkitAudioContext;
    if (audio || !Ctx) return;
    try {
      audio = new Ctx();
      master = audio.createGain();
      master.gain.value = 0.5;
      master.connect(audio.destination);
      $('sound').hidden = false;
      showSound();
    } catch (_) { audio = null; }
  }
  function showSound() {
    $('sound').textContent = muted ? '🔇' : '🔊';
    $('sound').setAttribute('aria-pressed', String(!muted));
  }
  $('sound').addEventListener('click', () => {
    muted = !muted;
    if (master) master.gain.setTargetAtTime(muted ? 0 : 0.5, audio.currentTime, 0.05);
    showSound();
  });
  function bell(freq, at, length, gain) {
    for (const [ratio, level] of [[1, 1], [2, 0.35], [3.01, 0.12]]) {
      const o = audio.createOscillator(), g = audio.createGain();
      o.type = 'sine';
      o.frequency.value = freq * ratio;
      g.gain.setValueAtTime(0.0001, at);
      g.gain.exponentialRampToValueAtTime(gain * level, at + 0.012);
      g.gain.exponentialRampToValueAtTime(0.0001, at + length / ratio + 0.5);
      o.connect(g).connect(master);
      o.start(at);
      o.stop(at + length + 0.7);
    }
  }
  function noise(at, length, from, to, gain) {
    const n = audio.sampleRate * length, buf = audio.createBuffer(1, n, audio.sampleRate), d = buf.getChannelData(0);
    for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / n);
    const src = audio.createBufferSource(), f = audio.createBiquadFilter(), g = audio.createGain();
    src.buffer = buf; f.type = 'bandpass';
    f.frequency.setValueAtTime(from, at);
    f.frequency.exponentialRampToValueAtTime(to, at + length);
    g.gain.value = gain;
    src.connect(f).connect(g).connect(master);
    src.start(at);
  }
  // « Happy Birthday to You » (domaine public) : demi-tons depuis le do 5.
  const SONG = [[-5, .75], [-5, .25], [-3, 1], [-5, 1], [0, 1], [-1, 2], [-5, .75], [-5, .25], [-3, 1], [-5, 1], [2, 1], [0, 2],
    [-5, .75], [-5, .25], [7, 1], [4, 1], [0, 1], [-1, 1], [-3, 2], [5, .75], [5, .25], [4, 1], [0, 1], [2, 1], [0, 3]];
  function play() {
    if (!audio) return;
    let at = audio.currentTime + 0.5;
    for (const [n, beats] of SONG) {
      bell(523.25 * Math.pow(2, n / 12), at, beats * 0.46, 0.22);
      at += beats * 0.46;
    }
  }

  // ---------- Scène ----------
  const canvas = $('sky'), ctx = canvas.getContext('2d');
  let W = 0, H = 0, dpr = 1;
  const PALETTE = {
    classic: ['#f3d58c', '#b8bfe3', '#ffffff', '#ff9d7a', '#8fd3ff'],
    romantic: ['#ff8fb1', '#ffd1dc', '#ffffff', '#f3d58c', '#ff5d8f'],
    family: ['#ffd589', '#ff9d5c', '#ffffff', '#ffe9c4', '#8fd3a8'],
    friends: ['#a8f0e2', '#b69cff', '#ffffff', '#ffd166', '#ff8fd8'],
  }[gift ? gift.mood : 'classic'];
  const CAKE = {
    classic: ['#fbf5e4', '#e4d3a6', '#5a64a0'], romantic: ['#fff1f4', '#f4bccb', '#c2416f'],
    family: ['#fff6e6', '#f2cd96', '#b8691d'], friends: ['#f5f1ff', '#cdbff7', '#6a4fe0'],
  }[gift ? gift.mood : 'classic'];
  const rand = (a, b) => a + Math.random() * (b - a);
  let stars = [], bits = [], smoke = [], rockets = [], sparks = [];

  function resize() {
    dpr = Math.min(devicePixelRatio || 1, 2);
    W = innerWidth; H = innerHeight;
    canvas.width = W * dpr; canvas.height = H * dpr;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    stars = Array.from({ length: Math.round(Math.min(150, W * H / 5200)) }, () => ({
      x: Math.random() * W, y: Math.random() * H * 0.9, r: rand(0.4, 1.5), s: rand(0.4, 1.8), p: rand(0, 6.28),
    }));
  }
  addEventListener('resize', resize);
  resize();

  const candles = Array.from({ length: 5 }, (_, i) => ({ i, lit: true, out: 0, seed: i * 1.7 }));
  let cakeIn = 0;     // entrée du gâteau, 0 -> 1 (au temps réel : juste sur un téléphone lent)
  let cakeAt = 0;
  let glow = 0;       // lumière des bougies, suit le nombre de flammes
  const layout = () => {
    const w = Math.min(330, W * 0.78, H * 0.56), cx = W / 2;
    const base = Math.min(H * 0.86, H - 40);
    return { w, cx, base, h1: w * 0.30, h2: w * 0.24 };
  };
  const ease = (t) => 1 - Math.pow(1 - t, 3);
  const candleAt = (c, L) => {
    const top = L.base - L.h1 - L.h2;
    const u = (c.i - 2) / 2;
    return { x: L.cx + u * L.w * 0.25, y: top + Math.abs(u) * -L.w * 0.012 + L.w * 0.02, h: L.w * 0.17 };
  };

  function roundRect(x, y, w, h, r) {
    ctx.beginPath();
    ctx.moveTo(x + r, y); ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath();
  }
  function tier(cx, bottom, w, h, light) {
    const x = cx - w / 2, y = bottom - h;
    const g = ctx.createLinearGradient(x, 0, x + w, 0);
    g.addColorStop(0, CAKE[1]); g.addColorStop(0.35, CAKE[0]); g.addColorStop(1, CAKE[1]);
    ctx.fillStyle = g; roundRect(x, y, w, h, 14); ctx.fill();
    // Ombre du bas, puis glaçage coulant.
    const sh = ctx.createLinearGradient(0, y, 0, bottom);
    sh.addColorStop(0, 'rgba(0,0,0,0)'); sh.addColorStop(1, 'rgba(96,48,20,.26)');
    ctx.fillStyle = sh; roundRect(x, y, w, h, 14); ctx.fill();
    // Lumière chaude des bougies sur la crème.
    ctx.fillStyle = `rgba(255,196,120,${0.16 * light})`; roundRect(x, y, w, h, 14); ctx.fill();
    const n = Math.round(w / 26), step = w / n;
    ctx.fillStyle = CAKE[2];
    ctx.beginPath(); ctx.moveTo(x + 14, y - 2); ctx.arcTo(x, y - 2, x, y + 14, 14); ctx.lineTo(x, y + h * 0.2);
    for (let i = 0; i < n; i++) {
      const d = h * (0.24 + 0.17 * Math.abs(Math.sin(i * 2.3 + w)));
      const a = x + i * step, b = a + step;
      ctx.lineTo(a, y + d - step / 2);
      ctx.arc(a + step / 2, y + d - step / 2, step / 2, Math.PI, 0, true);
      ctx.lineTo(b, y + h * 0.2);
    }
    ctx.lineTo(x + w, y + 14); ctx.arcTo(x + w, y - 2, x + w - 14, y - 2, 14); ctx.closePath(); ctx.fill();
    ctx.fillStyle = `rgba(255,255,255,${0.10 + 0.10 * light})`; roundRect(x + 10, y + 2, w - 20, 4, 2); ctx.fill();
    ctx.fillStyle = PALETTE[0];
    for (let i = 0; i < n; i += 2) { ctx.beginPath(); ctx.arc(x + (i + 0.5) * step, bottom - h * 0.16, 2.6, 0, 7); ctx.fill(); }
  }
  function flame(x, y, s, t, seed) {
    const f = Math.sin(t * 9 + seed) * 0.6 + Math.sin(t * 17.3 + seed * 2.1) * 0.4;
    const h = s * (1 + f * 0.09), lean = f * s * 0.09;
    ctx.save();
    ctx.globalCompositeOperation = 'lighter';
    let g = ctx.createRadialGradient(x, y - h * 0.45, 0, x, y - h * 0.45, s * 2.4);
    g.addColorStop(0, 'rgba(255,186,92,.42)'); g.addColorStop(1, 'rgba(255,150,60,0)');
    ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y - h * 0.45, s * 2.4, 0, 7); ctx.fill();
    ctx.restore();
    const drop = (k, color) => {
      ctx.fillStyle = color; ctx.beginPath(); ctx.moveTo(x + lean * k, y - h * k);
      ctx.bezierCurveTo(x + s * 0.34 * k, y - h * 0.45 * k, x + s * 0.30 * k, y, x, y);
      ctx.bezierCurveTo(x - s * 0.30 * k, y, x - s * 0.34 * k, y - h * 0.45 * k, x + lean * k, y - h * k);
      ctx.fill();
    };
    drop(1, '#ff9b3d'); drop(0.74, '#ffd36b'); drop(0.42, '#fff8e2');
  }

  function drawCake(t) {
    const L = layout(), lit = candles.filter((c) => c.lit).length / candles.length;
    glow += (lit - glow) * 0.06;
    const off = (1 - ease(cakeIn)) * (H - L.base + L.h1 + L.h2 + 120);
    ctx.save(); ctx.translate(0, off);
    const top = L.base - L.h1 - L.h2;
    const g = ctx.createRadialGradient(L.cx, top, 0, L.cx, top, L.w * 1.5);
    g.addColorStop(0, `rgba(255,178,92,${0.30 * glow})`); g.addColorStop(1, 'rgba(255,150,60,0)');
    ctx.fillStyle = g; ctx.fillRect(0, -H, W, H * 3);
    // Assiette
    ctx.fillStyle = 'rgba(0,0,0,.35)'; ctx.beginPath(); ctx.ellipse(L.cx, L.base + 12, L.w * 0.62, 12, 0, 0, 7); ctx.fill();
    ctx.fillStyle = '#e9e6dc'; ctx.beginPath(); ctx.ellipse(L.cx, L.base + 2, L.w * 0.58, 11, 0, 0, 7); ctx.fill();
    ctx.fillStyle = '#c9c4b4'; ctx.beginPath(); ctx.ellipse(L.cx, L.base + 5, L.w * 0.58, 10, 0, 0, Math.PI); ctx.fill();
    tier(L.cx, L.base, L.w, L.h1, glow);
    tier(L.cx, L.base - L.h1, L.w * 0.7, L.h2, glow);
    for (const c of candles) {
      const p = candleAt(c, L), cw = Math.max(8, L.w * 0.034);
      const cg = ctx.createLinearGradient(p.x - cw / 2, 0, p.x + cw / 2, 0);
      cg.addColorStop(0, PALETTE[c.i % 2 ? 1 : 0]); cg.addColorStop(0.5, '#fff'); cg.addColorStop(1, PALETTE[c.i % 2 ? 1 : 0]);
      ctx.fillStyle = cg; roundRect(p.x - cw / 2, p.y - p.h, cw, p.h, 3); ctx.fill();
      ctx.strokeStyle = '#3a2d2a'; ctx.lineWidth = 1.6;
      ctx.beginPath(); ctx.moveTo(p.x, p.y - p.h); ctx.lineTo(p.x, p.y - p.h - 7); ctx.stroke();
      if (c.lit) flame(p.x, p.y - p.h - 5, L.w * 0.105, t, c.seed);
    }
    ctx.restore();
  }

  function blowOut(c) {
    if (!c.lit) return;
    c.lit = false;
    const p = candleAt(c, layout());
    for (let i = 0; i < 10; i++) smoke.push({ x: p.x, y: p.y - p.h - 8, vx: rand(-0.25, 0.25), vy: rand(-1.1, -0.5), r: rand(3, 6), a: 0.35, p: rand(0, 6) });
    if (navigator.vibrate) navigator.vibrate(12);
    if (audio && !muted) noise(audio.currentTime, 0.22, 1400, 300, 0.5);
    if (candles.every((x) => !x.lit)) setTimeout(party, calm ? 0 : 1100);
  }

  function burst(x, y, color, n) {
    const hue = color || PALETTE[Math.floor(Math.random() * PALETTE.length)];
    for (let i = 0; i < n; i++) {
      const a = (i / n) * 6.283 + rand(-0.06, 0.06), v = rand(1.6, 5.4);
      sparks.push({ x, y, px: x, py: y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, life: 1, fade: rand(0.009, 0.018), color: Math.random() < 0.2 ? '#fff' : hue });
    }
    if (audio && !muted) noise(audio.currentTime, 0.5, 220, 60, 0.35);
  }
  function rocket() {
    rockets.push({ x: rand(W * 0.15, W * 0.85), y: H + 10, vy: -rand(H * 0.0135, H * 0.0175), top: rand(H * 0.12, H * 0.42) });
  }
  function confetti(n) {
    for (let i = 0; i < n; i++) bits.push({
      x: rand(0, W), y: rand(-H * 0.6, -10), vx: rand(-0.6, 0.6), vy: rand(1.4, 3.2), w: rand(5, 9), h: rand(8, 14),
      r: rand(0, 6), vr: rand(-0.12, 0.12), t: rand(0, 6), color: PALETTE[i % PALETTE.length],
    });
  }

  let last = 0, nextRocket = 0, partyAt = 0;
  function frame(now) {
    const t = now / 1000, dt = Math.min(2.2, (now - last) / 16.67 || 1);
    last = now;
    const stage = body.dataset.stage;
    ctx.clearRect(0, 0, W, H);
    for (const s of stars) {
      ctx.globalAlpha = (0.25 + 0.55 * (0.5 + 0.5 * Math.sin(t * s.s + s.p))) * (stage === 'cake' ? 1 - glow * 0.5 : 1);
      ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(s.x, s.y, s.r, 0, 7); ctx.fill();
    }
    ctx.globalAlpha = 1;
    if (stage === 'cake') { cakeIn = Math.min(1, (now - cakeAt) / (calm ? 1 : 1100)); drawCake(t); }

    smoke = smoke.filter((p) => p.a > 0.01);
    for (const p of smoke) {
      p.x += (p.vx + Math.sin(t * 2 + p.p) * 0.25) * dt; p.y += p.vy * dt; p.r += 0.18 * dt; p.a -= 0.0045 * dt;
      ctx.fillStyle = `rgba(214,216,230,${Math.max(0, p.a)})`; ctx.beginPath(); ctx.arc(p.x, p.y, p.r, 0, 7); ctx.fill();
    }

    if (stage === 'party' && !calm) {
      if (now > nextRocket) { rocket(); nextRocket = now + (now - partyAt < 9000 ? rand(260, 700) : rand(1600, 3200)); }
      ctx.save(); ctx.globalCompositeOperation = 'lighter'; ctx.lineCap = 'round';
      for (const r of rockets) {
        const y0 = r.y; r.y += r.vy * dt;
        const g = ctx.createLinearGradient(0, r.y, 0, r.y + 46);
        g.addColorStop(0, 'rgba(255,236,190,.9)'); g.addColorStop(1, 'rgba(255,190,110,0)');
        ctx.strokeStyle = g; ctx.lineWidth = 2.4; ctx.beginPath(); ctx.moveTo(r.x, y0 + 40); ctx.lineTo(r.x, r.y); ctx.stroke();
        if (r.y <= r.top) { r.done = true; burst(r.x, r.y, null, Math.min(90, 40 + W / 12)); }
      }
      rockets = rockets.filter((r) => !r.done);
      sparks = sparks.filter((p) => p.life > 0);
      for (const p of sparks) {
        p.px = p.x; p.py = p.y; p.vx *= Math.pow(0.975, dt); p.vy = p.vy * Math.pow(0.975, dt) + 0.045 * dt;
        p.x += p.vx * dt; p.y += p.vy * dt; p.life -= p.fade * dt;
        ctx.globalAlpha = Math.max(0, p.life); ctx.strokeStyle = p.color; ctx.lineWidth = 2.2;
        ctx.beginPath(); ctx.moveTo(p.px - p.vx, p.py - p.vy); ctx.lineTo(p.x, p.y); ctx.stroke();
      }
      ctx.restore(); ctx.globalAlpha = 1;
      bits = bits.filter((b) => b.y < H + 20);
      for (const b of bits) {
        b.t += 0.09 * dt; b.r += b.vr * dt; b.x += (b.vx + Math.sin(b.t) * 0.9) * dt; b.y += b.vy * dt;
        ctx.save(); ctx.translate(b.x, b.y); ctx.rotate(b.r); ctx.scale(1, Math.cos(b.t * 1.4));
        ctx.fillStyle = b.color; ctx.fillRect(-b.w / 2, -b.h / 2, b.w, b.h); ctx.restore();
      }
    }
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);

  // ---------- Déroulé ----------
  function open() {
    if (body.dataset.stage !== 'gift' || !gift || body.classList.contains('opening')) return;
    startAudio();
    if (audio) [0, 4, 7, 12].forEach((n, i) => bell(523.25 * Math.pow(2, n / 12), audio.currentTime + i * 0.09, 0.3, 0.16));
    body.classList.add('opening');
    setTimeout(() => {
      body.dataset.stage = 'cake';
      body.classList.remove('opening');
      cakeAt = performance.now();
      $('mic').hidden = !(navigator.mediaDevices && navigator.mediaDevices.getUserMedia);
    }, calm ? 0 : 1050);
  }
  $('open').addEventListener('click', open);

  // Au doigt (ou à la souris) : on souffle les flammes que l'on touche.
  function touch(e) {
    if (body.dataset.stage !== 'cake' || cakeIn < 0.9) return;
    const L = layout();
    for (const c of candles) {
      const p = candleAt(c, L);
      if (Math.hypot(e.clientX - p.x, e.clientY - (p.y - p.h - 14)) < Math.max(26, L.w * 0.1)) blowOut(c);
    }
  }
  canvas.addEventListener('pointerdown', touch);
  canvas.addEventListener('pointermove', (e) => { if (e.pressure > 0 || e.pointerType !== 'mouse' || e.buttons) touch(e); });
  // Au clavier : Entrée ou Espace souffle une bougie.
  addEventListener('keydown', (e) => {
    if (body.dataset.stage !== 'cake' || !['Enter', ' '].includes(e.key) || (e.target.closest && e.target.closest('button'))) return;
    const c = candles.find((x) => x.lit);
    if (c) blowOut(c);
  });

  // Au micro, seulement si la personne le demande. Rien n'est enregistré :
  // on mesure la force du souffle, puis le micro est coupé.
  let stream = null;
  function stopMic() { if (stream) stream.getTracks().forEach((tr) => tr.stop()); stream = null; }
  $('mic').addEventListener('click', async () => {
    if (stream) return;
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
      startAudio();
      const an = audio.createAnalyser();
      an.fftSize = 512;
      audio.createMediaStreamSource(stream).connect(an);
      const data = new Uint8Array(an.frequencyBinCount);
      $('mic').textContent = T.listening;
      let strong = 0;
      const listen = () => {
        if (!stream || body.dataset.stage !== 'cake') return stopMic();
        an.getByteFrequencyData(data);
        // Un souffle remplit les basses et les médiums en même temps.
        let sum = 0;
        for (let i = 1; i < 60; i++) sum += data[i];
        strong = sum / 59 > 95 ? strong + 1 : Math.max(0, strong - 1);
        if (strong > 7) { strong = 2; const c = candles.find((x) => x.lit); if (c) blowOut(c); }
        requestAnimationFrame(listen);
      };
      listen();
    } catch (_) {
      stopMic();
      $('mic').hidden = true;
      $('blow-hint').textContent = T.denied;
    }
  });
  addEventListener('pagehide', stopMic);

  function party() {
    if (body.dataset.stage !== 'cake') return;
    stopMic();
    const h = $('headline');
    h.textContent = '';
    const title = `${T.happy} ${gift.to}`;
    h.setAttribute('aria-label', title);
    let i = 0;
    title.split(' ').forEach((word, w, all) => {
      const box = document.createElement('span');
      box.style.animation = 'none';
      box.setAttribute('aria-hidden', 'true');
      for (const ch of Array.from(word)) {
        const s = document.createElement('span');
        s.textContent = ch;
        s.style.setProperty('--i', String(i++));
        box.append(s);
      }
      h.append(box);
      if (w < all.length - 1) h.append(' ');
    });
    body.dataset.stage = 'party';
    partyAt = performance.now();
    nextRocket = partyAt;
    if (!calm) confetti(Math.min(160, W / 3));
    play();
  }
  $('replay').addEventListener('click', () => {
    candles.forEach((c) => { c.lit = true; });
    smoke = []; bits = []; rockets = []; sparks = []; cakeIn = 0; glow = 0;
    $('mic').textContent = T.mic;
    body.dataset.stage = 'gift';
  });
})();
