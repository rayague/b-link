import { gsap } from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import { SplitText } from 'gsap/SplitText';
import { read, verses, dress, pieces, emojis, TEXT } from './data.js';
import { createScene } from './scene.js';
import * as sound from './sound.js';

gsap.registerPlugin(ScrollTrigger, SplitText);
ScrollTrigger.config({ ignoreMobileResize: true });
const $ = (id) => document.getElementById(id), root = document.documentElement;
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const gift = read(location.hash);
addEventListener('hashchange', () => location.reload()); // autre surprise, même onglet
history.scrollRestoration = 'manual';
const lang = gift ? gift.lang : (navigator.language || 'fr').startsWith('fr') ? 'fr' : 'en', T = TEXT[lang];
root.lang = lang; document.title = T.title;

// ---------- Textes (jamais de HTML venu du lien) ----------
const put = (id, text) => { $(id).textContent = text; };
const image = ({ e, src }, cls) => { const img = new Image(); img.src = src; img.alt = e; img.className = cls; img.draggable = false; return img; };
function avatar(box) {
  if (!gift.avatar) { box.remove(); return; }
  const [a, b] = gift.avatar.colors, img = new Image(); img.src = gift.avatar.src; img.alt = '';
  box.style.setProperty('--a', a); box.style.setProperty('--b', b); box.classList.toggle('bust', gift.avatar.bust);
  img.onerror = () => box.remove(); box.append(img); box.hidden = false;
}
if (!gift) {
  put('from', T.broken); put('open-hint', T.brokenHint); $('open').hidden = true; root.classList.add('broken');
} else {
  root.dataset.mood = gift.mood;
  put('from', T.from(gift.from, gift.to)); put('open-hint', T.open); $('open').setAttribute('aria-label', T.open);
  put('scroll', T.scroll); put('sky-line', T.sky); put('wish', T.wish); put('blow', T.blow); put('mic', T.mic);
  put('headline', `${T.happy} ${gift.to}`);
  // Le mot le plus long tient toujours sur une ligne.
  const longest = Math.max(12, ...gift.to.split(/\s+/).map((w) => [...w].length)); $('headline').style.setProperty('--fit', String(Math.max(5, 146 / longest))); $('headline').classList.toggle('wrap', longest > 28); put('keep', T.keep); $('message').replaceChildren(...pieces(gift.message).map((x) => (typeof x === 'string' ? x : image(x, 'e'))));
  document.querySelectorAll('.signature').forEach((e) => { e.textContent = gift.from; });
  put('replay', T.replay); $('cta').children[0].textContent = T.cta[0]; $('cta').children[1].textContent = T.cta[1];
  $('sound').setAttribute('aria-label', T.sound); document.querySelectorAll('.avatar').forEach(avatar);
}

// Sans 3D, ou avec moins de mouvement : la même lettre, posée et lisible.
function still() {
  root.classList.add('still'); root.classList.remove('locked'); root.dataset.stage = 'party'; $('replay').hidden = true;
}

if (gift) boot(); else root.classList.add('ready');

async function boot() {
  let world;
  const t0 = performance.now(), lap = (n) => __DEV__ ? console.log(n, Math.round(performance.now() - t0)) : 0;
  try { world = createScene($('sky'), gift); } catch (e) { $('sky').remove(); still(); root.classList.add('ready'); return; }
  const { S } = world; lap('scène');
  await Promise.race([document.fonts.load('40px "Young Serif"', gift.to + gift.message.slice(0, 60)), new Promise((r) => setTimeout(r, 1800))]).catch(() => {});
  lap('police'); world.name(); lap('prénom');
  $('sky').addEventListener('webglcontextlost', (e) => { e.preventDefault(); if (!root.classList.contains('still')) { gsap.ticker.remove(tick); $('sky').hidden = true; still(); } });

  if (calm) {
    // Une seule image, sans boucle d'animation.
    const pose = () => { world.resize(); Object.assign(S, { release: 1, lift: 1, box: 0, dim: 0.75 }); world.update(4); world.render(); };
    await world.ready(); await world.rest(); still(); pose(); addEventListener('resize', pose); root.classList.add('ready'); return;
  }
  await world.ready(); lap('cadeau prêt');
  const loaded = world.rest().then(() => lap('tout prêt'));

  // ---------- Matière du récit ----------
  const parts = verses(gift.message), big = [], nodes = parts.map((t) => {
    // Les émojis de la phrase, en grand et en 3D, au-dessus des mots.
    const v = document.createElement('div'), row = document.createElement('div'), p = document.createElement('p'), d = dress(t);
    v.className = 'verse'; row.className = `emo n${d.emojis.length}`; p.textContent = d.words; if (d.words.length > 130) v.classList.add('long');
    big.push(d.emojis.map((x) => { const s = document.createElement('span'); s.append(image(x, '')); row.append(s); return s; }));
    if (d.emojis.length) v.append(row); v.append(p); $('verses').append(v); return v;
  });
  const SLOT = 1.25, SKY = 2.5, CAKE = 1.35, total = parts.length * SLOT + SKY + CAKE;
  $('story').style.height = `${(total + 1) * 100}lvh`;
  let tl = null, splits = [], stage = 'gift', atCake = false;

  // ---------- Boucle ----------
  let hidden = document.hidden;
  // Une seule strophe existe à la fois.
  const reveal = () => { const at = tl ? tl.time() : 0; root.classList.toggle('reading', stage !== 'gift' && stage !== 'party' && S.lift > 0.7 && at < parts.length * SLOT - 0.1); nodes.forEach((n, i) => { const on = stage !== 'gift' && stage !== 'party' && at > i * SLOT - 0.06 && at < (i + 1) * SLOT; if (n.on !== on) { n.on = on; n.style.visibility = on ? 'visible' : 'hidden'; } }); };
  function tick(_, delta) { if (hidden) return; reveal(); world.update(Math.min(delta, 60) / 1000); world.render(); world.adapt(delta); }
  gsap.ticker.lagSmoothing(200, 33); gsap.ticker.add(tick);
  document.addEventListener('visibilitychange', () => { hidden = document.hidden; sound.pause(hidden); });
  let lastW = innerWidth;
  addEventListener('resize', () => { world.resize(); if (innerWidth !== lastW) { lastW = innerWidth; } });
  addEventListener('pointermove', (e) => { world.pointer.x = (e.clientX / innerWidth) * 2 - 1; world.pointer.y = (e.clientY / innerHeight) * 2 - 1; }, { passive: true });
  root.classList.add('ready');
  gsap.from('#gift > *', { y: 26, autoAlpha: 0, duration: 1.1, stagger: 0.14, ease: 'power3.out', delay: 0.15 });

  // ---------- Récit ----------
  const words = (i) => splits[i].words;
  function build() {
    splits = nodes.map((n) => SplitText.create(n.querySelector('p'), { type: 'words', wordsClass: 'w', aria: 'none' }));
    const c = S.cam, end = parts.length * SLOT; let line = 0;
    tl = gsap.timeline({ defaults: { ease: 'none' }, scrollTrigger: { trigger: '#story', start: 'top top', end: 'bottom bottom', scrub: 0.9, onUpdate: (s) => {
      const at = s.progress * total, i = Math.floor(at / SLOT); if (i !== line && i > line && i < parts.length) sound.verse(i); if (at > end + 0.5 && line <= parts.length) { sound.chime([0, 4, 7, 12, 16, 19, 24], 0.11, 0.06); line = parts.length + 1; } line = Math.max(line, i);
      root.classList.toggle('moved', at > 0.15); atCake = at > total - 0.28;
    } } });
    // Montée parmi les lanternes : on serpente, une étape par strophe.
    parts.forEach((_, i) => {
      const k = (i + 1) / parts.length, side = i % 2 ? -1 : 1;
      tl.to(c, { x: side * 0.8, y: 5 + k * 7, z: 8 - k * 2.5, tx: -side * 1.1, ty: 6.4 + k * 6.4, tz: -10, duration: SLOT, ease: 'sine.inOut' }, i * SLOT);
      if (i) tl.fromTo(words(i), { opacity: 0, y: 34, rotationX: -55, z: -120 }, { opacity: 1, y: 0, rotationX: 0, z: 0, duration: 0.3, stagger: { amount: 0.2 }, ease: 'power2.out' }, i * SLOT - 0.05);
      if (i && big[i].length) tl.fromTo(big[i], { autoAlpha: 0, y: 130, scale: 0.2, rotation: side * -50, z: -260 }, { autoAlpha: 1, y: 0, scale: 1, rotation: 0, z: 0, duration: 0.34, stagger: 0.05, ease: 'back.out(1.9)' }, i * SLOT - 0.1);
      if (big[i].length) tl.to(big[i], { autoAlpha: 0, y: -170, scale: 1.7, rotation: side * 24, z: 220, immediateRender: false, duration: 0.26, stagger: 0.03, ease: 'power2.in' }, (i + 1) * SLOT - 0.38);
      tl.to(words(i), { opacity: 0, y: -40, z: 90, immediateRender: false, duration: 0.2, stagger: { amount: 0.12 }, ease: 'power1.in' }, (i + 1) * SLOT - 0.36);
    });
    tl.to(S, { rise: 5, duration: total }, 0)
      .to(c, { x: 0, y: 12.4, z: 5.5, tx: 0, ty: 13.0, tz: -14, duration: 0.6, ease: 'sine.inOut' }, end)
      .to(S, { gather: 1, duration: 1.05, ease: 'sine.inOut' }, end - 0.05).to(S, { part: 1, dim: 0.62, duration: 0.8 }, end)
      .fromTo('#sky-line', { autoAlpha: 0, y: 24 }, { autoAlpha: 1, y: 0, duration: 0.25 }, end + 0.75)
      .to(c, { z: 3.6, duration: 0.95 }, end + 0.6).to('#sky-line', { autoAlpha: 0, y: -20, duration: 0.2 }, end + SKY - 0.75)
      .to(S, { gather: 0, duration: 0.7, ease: 'sine.in' }, end + SKY - 0.75).to(S, { part: 0, dim: 0.85, duration: 0.8 }, end + SKY - 0.6)
      .to(S, { cake: 1, duration: 1.2, ease: 'none' }, end + SKY - 0.45).to(S, { sparks: 0.4, duration: 0.8 }, end + SKY - 0.2).to(S, { lamp: 1, duration: 0.5 }, end + SKY + 0.2)
      .fromTo('#cake', { autoAlpha: 0, y: 30 }, { autoAlpha: 1, y: 0, duration: 0.25 }, total - 0.45).set({}, {}, total);
  }

  // ---------- 1. Le cadeau ----------
  root.dataset.stage = 'gift';
  async function open() {
    if (stage !== 'gift') return; stage = 'opening';
    if (sound.start()) $('sound').hidden = false; navigator.vibrate?.(12);
    // Téléphone lent : le cadeau frémit jusqu'à ce que tout soit prêt.
    const tremble = gsap.to(S, { shake: 0.5, duration: 0.6 }); await loaded; tremble.kill();
    sound.open(); navigator.vibrate?.([12, 40, 12, 40, 30]);
    const o = gsap.timeline({ onComplete: () => { stage = 'story'; root.dataset.stage = 'story'; root.classList.remove('locked'); world.shadows(false); ScrollTrigger.refresh(); } });
    o.to('#gift', { autoAlpha: 0, y: -24, duration: 0.45, ease: 'power2.in' }, 0)
      .to(S, { shake: 1, duration: 0.5, ease: 'power2.in' }, 0).set(S, { shake: 0 }, 0.6)
      .to(S, { lid: 1.7, duration: 1.7, ease: 'power2.out' }, 0.6)
      .to(S, { beam: 1.05, duration: 0.35, ease: 'power2.out' }, 0.62).to(S, { beam: 0, duration: 2.1, ease: 'power1.inOut' }, 1.2)
      .fromTo(S, { ring: 0.5, ringK: 1 }, { ring: 16, ringK: 0, duration: 3.2, ease: 'power1.out' }, 0.62)
      .to(S, { release: 1, duration: 4.4, ease: 'power1.out' }, 0.66)
      .to(S, { lift: 1, duration: 3.6, ease: 'power2.inOut' }, 0.95).to(S, { box: 0, boxY: -1.6, duration: 1.0, ease: 'power2.in' }, 2.3)
      .fromTo(words(0), { opacity: 0, y: 34, rotationX: -55, z: -120 }, { opacity: 1, y: 0, rotationX: 0, z: 0, duration: 0.9, stagger: { amount: 0.8 }, ease: 'power3.out' }, 3.2)
      .fromTo('#scroll', { autoAlpha: 0 }, { autoAlpha: 1, duration: 0.6 }, 4.5);
    if (big[0].length) o.fromTo(big[0], { autoAlpha: 0, y: 160, scale: 0.1, rotation: 60 }, { autoAlpha: 1, y: 0, scale: 1, rotation: 0, duration: 1.3, stagger: 0.12, ease: 'back.out(1.8)' }, 3);
  }
  build(); gsap.set(nodes.flatMap((_, i) => words(i)), { opacity: 0 }); if (big.flat().length) gsap.set(big.flat(), { autoAlpha: 0 });
  $('open').addEventListener('click', open);

  // ---------- 2. Les bougies ----------
  function out(i, wind) {
    if (stage !== 'story' || !atCake || S.cake < 0.97 || !world.blow(i, wind)) return;
    navigator.vibrate?.(12); sound.puff();
    if (world.lit().every((x) => !x)) party();
  }
  let last = null;
  function touch(e) {
    if (stage !== 'story' || !atCake) return; const r = world.reach();
    world.flames().forEach((f, i) => { if (Math.hypot(e.clientX - f.x, e.clientY - f.y) < r) out(i, last ? Math.max(-0.8, Math.min(0.8, (e.clientX - last) * 0.05)) : 0.3); }); last = e.clientX;
  }
  addEventListener('pointerdown', (e) => { last = null; if (!e.target.closest?.('button,a')) touch(e); });
  addEventListener('pointermove', (e) => { if (e.pointerType !== 'mouse' || e.buttons) touch(e); }, { passive: true });
  const next = () => world.lit().findIndex((x) => x);
  addEventListener('keydown', (e) => { if (['Enter', ' '].includes(e.key) && !e.target.closest?.('button,a') && stage === 'story' && atCake) { e.preventDefault(); out(next(), 0.3); } });

  // Au micro, seulement si la personne le demande. Rien n'est enregistré :
  // on mesure la force du souffle, puis le micro est coupé.
  let stream = null; const stopMic = () => { stream?.getTracks().forEach((t) => t.stop()); stream = null; };
  $('mic').hidden = !navigator.mediaDevices?.getUserMedia;
  $('mic').addEventListener('click', async () => {
    if (stream) return;
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
      sound.start(); const ctx = sound.context(), an = ctx.createAnalyser(); an.fftSize = 512; ctx.createMediaStreamSource(stream).connect(an);
      const data = new Uint8Array(an.frequencyBinCount); put('mic', T.listening); let strong = 0;
      const listen = () => {
        if (!stream || stage !== 'story' || !atCake) { put('mic', T.mic); return stopMic(); }
        // Un souffle remplit les basses et les médiums en même temps.
        an.getByteFrequencyData(data); let sum = 0; for (let i = 1; i < 60; i++) sum += data[i];
        strong = sum / 59 > 95 ? strong + 1 : Math.max(0, strong - 1); if (strong > 7) { strong = 2; out(next(), 0.7); }
        requestAnimationFrame(listen);
      };
      listen();
    } catch (_) { stopMic(); $('mic').hidden = true; put('blow', T.denied); }
  });
  addEventListener('pagehide', stopMic);

  // ---------- 3. La fête ----------
  let show = null, title = null;
  // Les émojis du message jaillissent du gâteau, puis flottent vers le ciel.
  const own = [...new Map([...emojis(gift.message), ...emojis('🎂🎉💖🎈')].map((x) => [x.src, x])).values()];
  function burst() {
    const box = $('burst'), n = innerWidth < 700 ? 16 : 24, { width: w, height: h } = box.getBoundingClientRect(), wide = w > h * 1.2;
    box.replaceChildren(); for (let i = 0; i < n; i++) {
      const s = image(own[i % own.length], ''), size = gsap.utils.random(34, 78), a = (-90 + gsap.utils.random(-62, 62)) * Math.PI / 180, r = gsap.utils.random(0.3, 0.72) * h; s.alt = ''; s.width = s.height = size; box.append(s);
      const x = w * (wide ? 0.72 : 0.5) + Math.cos(a) * r * 0.75, y = h * 0.68 + Math.sin(a) * r;
      gsap.timeline({ delay: i * 0.05 }).fromTo(s, { x: w * (wide ? 0.72 : 0.5) - size / 2, y: h * 0.68, scale: 0, rotation: gsap.utils.random(-180, 180) }, { x, scale: 1, rotation: gsap.utils.random(-25, 25), duration: 1.5, ease: 'power3.out' }, 0)
        .to(s, { y, duration: 1.5, ease: 'power3.out' }, 0).to(s, { y: `-=${h * 1.15}`, x: `+=${gsap.utils.random(-60, 60)}`, rotation: `+=${gsap.utils.random(-50, 50)}`, duration: gsap.utils.random(7, 12), ease: 'sine.in', onComplete: () => s.remove() }, 1.35);
    }
  }
  function party() {
    stage = 'party'; stopMic(); root.classList.add('hold');
    title = title || SplitText.create('#headline', { type: 'words,chars', charsClass: 'ch', wordsClass: 'w' });
    gsap.set(title.chars, { autoAlpha: 0 });
    show = gsap.timeline({ onComplete: () => { root.classList.remove('hold'); } });
    show.to('#cake', { autoAlpha: 0, duration: 0.6 }, 0).to(S, { dim: 0.35, sparks: 0.35, duration: 1 }, 0)
      .to(S, { party: 1, duration: 2.6, ease: 'none' }, 0.9)
      .add(() => { world.party(true); burst(); sound.song(); for (let i = 0; i < 4; i++) gsap.delayedCall(i * 0.28, fire); }, 1.2)
      .add(() => { root.dataset.stage = 'party'; ScrollTrigger.refresh(); }, 1.3)
      .fromTo(title.chars, { autoAlpha: 0, y: 60, scale: 0.3, rotation: () => gsap.utils.random(-30, 30) }, { autoAlpha: 1, y: 0, scale: 1, rotation: 0, duration: 1, stagger: { amount: 0.9 }, ease: 'back.out(2.2)' }, 2.1)
      .fromTo('#finale .by', { autoAlpha: 0, y: 40, scale: 0.7 }, { autoAlpha: 1, y: 0, scale: 1, duration: 1, ease: 'back.out(1.8)' }, 3.2)
      .to(S, { dim: 0.7, sparks: 0.8, duration: 3 }, 4).fromTo('#more', { autoAlpha: 0 }, { autoAlpha: 1, duration: 0.8 }, 5);
    let n = 0; const fire = () => { if (stage !== 'party') return; const s = world.shoot(); if (s) sound.boom(1.05); };
    const volley = () => { if (stage !== 'party') return; if (!document.hidden) fire(); n++; show.next = gsap.delayedCall(n < 22 ? gsap.utils.random(0.28, 0.7) : gsap.utils.random(1.6, 3.4), volley); };
    show.next = gsap.delayedCall(2.6, volley);
  }
  // La fête s'efface quand la lettre monte.
  ScrollTrigger.create({ trigger: '#letter', start: 'top bottom', end: 'top 35%', scrub: true, onUpdate: (s) => { if (stage === 'party') gsap.set('#finale,#burst', { autoAlpha: 1 - s.progress }); } });

  $('replay').addEventListener('click', () => {
    root.classList.remove('hold'); show?.next?.kill(); show?.kill(); stage = 'gift'; atCake = false; root.classList.add('locked'); root.classList.remove('moved'); scrollTo(0, 0);
    world.party(false); world.relight(); world.shadows(true); put('mic', T.mic);
    ScrollTrigger.getAll().forEach((t) => t.scroll(0)); tl.progress(0); root.dataset.stage = 'gift'; ScrollTrigger.refresh();
    Object.assign(S, { release: 0, gather: 0, dim: 1, part: 0, rise: 0, sparks: 1, lift: 0, party: 0, box: 1, boxY: 0, cake: 0, lamp: 0, beam: 0, shake: 0, lid: 0, ring: 0, ringK: 0 });
    gsap.set('#finale,#burst', { clearProps: 'all' }); $('burst').replaceChildren(); if (big.flat().length) gsap.set(big.flat(), { autoAlpha: 0 }); gsap.set(words(0), { opacity: 0 }); gsap.set('#scroll', { autoAlpha: 0 }); gsap.set('#gift', { clearProps: 'all' }); gsap.from('#gift > *', { y: 20, autoAlpha: 0, duration: 0.8, stagger: 0.1 });
    $('open').focus({ preventScroll: true });
  });
  $('sound').addEventListener('click', () => { sound.mute(!sound.isMuted()); $('sound').setAttribute('aria-pressed', String(!sound.isMuted())); });
  if (__DEV__) window.__s = { world, S, gsap, total, open, out, state: () => ({ stage, atCake }) };
}
