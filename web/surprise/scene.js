// La scène : une seule caméra, un seul lieu. On quitte le cadeau, on monte
// parmi les lanternes, le ciel écrit le prénom, on redescend vers le gâteau.
import * as THREE from 'three';
import { PALETTES, color, time, makeSky, makeHills, makeWater, makeLanterns, makeSparks, writeName, makeFireworks, makeConfetti } from './world.js';
import { makeEnvironment, makeGift, makeCake } from './things.js';

export function createScene(canvas, gift) {
  const P = PALETTES[gift.mood], small = Math.min(innerWidth, innerHeight) < 600;
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance', stencil: false });
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.12;
  renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFShadowMap; renderer.shadowMap.autoUpdate = false;
  const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(46, 1, 0.1, 400);
  scene.environment = makeEnvironment(renderer, P); scene.environmentIntensity = 0.95;

  const sky = makeSky(P), hills = makeHills(P), water = makeWater(P, small ? 512 : 768), lanterns = makeLanterns(P, small ? 210 : 300), sparks = makeSparks(P, (small ? 2800 : 3400) + Math.min(24, gift.to.length) * 100),
    fire = makeFireworks(P), confetti = makeConfetti(P, small ? 180 : 280), box = makeGift(P), cake = makeCake(P);
  scene.add(sparks.userData.glow, sky, hills, water, lanterns, sparks, fire, confetti, box, cake);
  cake.visible = false;
  const key = new THREE.DirectionalLight('#ffe6c4', 2.3); key.position.set(-4, 8, 6); key.castShadow = true; key.shadow.mapSize.set(1024, 1024); key.shadow.radius = 5; key.shadow.bias = -0.0006; key.shadow.normalBias = 0.02;
  Object.assign(key.shadow.camera, { left: -3, right: 3, top: 4, bottom: -2, near: 1, far: 20 });
  const rim = new THREE.DirectionalLight(P.horizon, 2.2); rim.position.set(5, 4, -7);
  const burst = new THREE.PointLight('#ffffff', 0, 60, 1.1); burst.position.set(0, 9, 3);
  scene.add(key, rim, burst);

  // État animé par GSAP (défilement et événements).
  const S = { release: 0, gather: 0, dim: 1, part: 0, rise: 0, sparks: 1, lift: 0, party: 0, box: 1, boxY: 0, cake: 0, lamp: 0, beam: 0, shake: 0, lid: 0, ring: 0, ringK: 0, cam: { x: 0, y: 5, z: 8, tx: 0, ty: 6.4, tz: -10 } };
  const pointer = { x: 0, y: 0, sx: 0, sy: 0 };
  let W = 1, H = 1, ratio = Math.min(devicePixelRatio || 1, small ? 1.75 : 1.5), skip = 1, frameNo = 0;

  // Distance où un objet de largeur w et de hauteur h tient dans la vue.
  const fit = (w, h) => { const t = Math.tan((camera.fov * Math.PI) / 360); return Math.max(w / (2 * t * camera.aspect), h / (2 * t)); };
  // Écran large : le gâteau à droite, les mots à gauche (voir s.css).
  const wide = () => camera.aspect > 1.2;
  const poses = {
    gift: () => { const d = fit(3.5, 4.9); return [0, 1.9 + d * 0.13, d, 0, 1.75, 0]; },
    cake: () => { const d = fit(4.3, 5.4); return [0, 2.0 + d * 0.17, d, 0, 2.0, 0]; },
    party: () => { if (wide()) { const d = fit(6, 7.2); return [0, 1.7 + d * 0.06, d, 0, 3.0, 0]; } const d = fit(6.3, 9.4); return [0, 1.7 + d * 0.05, d, 0, 3.35, 0]; },
  };
  const NAME = new THREE.Vector3(0, 13.6, -14);
  function resize() {
    W = innerWidth; H = canvas.clientHeight || innerHeight;
    camera.aspect = W / H; camera.fov = W < H ? 50 : 40; camera.updateProjectionMatrix();
    renderer.setPixelRatio(ratio); renderer.setSize(W, H, false);
    const vh = H * ratio; for (const u of [sparks.userData.uniforms, fire.userData.uniforms]) { u.vh.value = vh; u.dpr.value = ratio; }
    cake.userData.vh.value = vh; sky.userData.stars.material.uniforms.dpr.value = ratio;
    const d = 5.5 - NAME.z, vis = 2 * d * Math.tan((camera.fov * Math.PI) / 360);
    sparks.userData.uniforms.scale.value = Math.min(vis * camera.aspect * 0.86, 15, (vis * 0.46) / sparks.userData.ratio);
  }
  const name = () => { writeName(sparks, gift.to, innerWidth < innerHeight); resize(); };

  const cur = new Array(6).fill(0), mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), smooth = (t) => t * t * (3 - 2 * t), look = new THREE.Vector3();
  let flash = 0; const flashColor = new THREE.Color(), pending = [];
  function shoot(first) {
    const wide = Math.min(9, 3 + camera.aspect * 5), r = fire.userData.launch((Math.random() - 0.5) * 2 * wide, 7.4 + Math.random() * 4.2, -7 - Math.random() * 6, 4.6 + Math.random() * 2.6);
    pending.push(r); return first ? r : r;
  }

  function update(dt) {
    time.value += dt;
    const c = S.cam; pointer.sx += (pointer.x - pointer.sx) * Math.min(1, dt * 3); pointer.sy += (pointer.y - pointer.sy) * Math.min(1, dt * 3);
    let p = mix(poses.gift(), [c.x, c.y, c.z, c.tx, c.ty, c.tz], smooth(S.lift));
    if (S.cake > 0) p = mix(p, poses.cake(), smooth(S.cake));
    if (S.party > 0) p = mix(p, poses.party(), smooth(S.party));
    p.forEach((v, i) => { cur[i] = v; });
    const near = Math.min(1, cur[2] / 9);
    camera.position.set(cur[0] + pointer.sx * 0.7 * near + Math.sin(time.value * 0.23) * 0.09, Math.max(0.5, cur[1] - pointer.sy * 0.35 * near + Math.sin(time.value * 0.31) * 0.06), cur[2]);
    camera.lookAt(look.set(cur[3], cur[4], cur[5]));
    camera.updateMatrixWorld();
    if (wide() && S.cake > 0) camera.setViewOffset(W, H, -0.21 * W * smooth(S.cake), 0, W, H); else if (camera.view) camera.clearViewOffset();
    sky.position.copy(camera.position); sky.position.y = 0;

    const l = lanterns.userData.uniforms, s = sparks.userData.uniforms;
    l.uRelease.value = S.release; l.uPart.value = S.part; l.uDim.value = S.dim; l.uRise.value = S.rise; s.uRelease.value = S.release; s.uGather.value = S.gather; s.uFade.value = S.sparks;
    const gl = sparks.userData.glow; gl.visible = S.gather > 0.3; gl.material.uniforms.k.value = Math.max(0, S.gather - 0.3) * 0.42; gl.scale.set(s.scale.value * 1.5, s.scale.value * sparks.userData.ratio * 2.6, 1);
    lanterns.visible = sparks.visible = S.release > 0;

    const u = box.userData; box.visible = S.box > 0.001;
    if (box.visible) {
      const bob = Math.sin(time.value * 1.3) * 0.05, sh = S.shake;
      box.position.set(Math.sin(time.value * 47) * 0.035 * sh, 0.1 + bob + S.boxY, 0); box.rotation.set(Math.sin(time.value * 41) * 0.05 * sh, 0.55 + Math.sin(time.value * 0.5) * 0.10, Math.sin(time.value * 1.1) * 0.02 + Math.sin(time.value * 53) * 0.05 * sh);
      box.scale.setScalar(S.box); const k = S.lid; u.lid.position.set(k * 1.9, 1.42 + Math.sin(Math.min(1, k) * Math.PI * 0.62) * 3.4 - Math.max(0, k - 0.6) * 5, -k * 0.7); u.lid.rotation.set(-k * 1.6, k * 1.2, -k * 2.7); u.lid.visible = k < 1.6;
      u.beam.material.uniforms.k.value = S.beam; u.beam.visible = S.beam > 0.002;
    }
    water.material.uniforms.uTime.value = time.value; water.material.uniforms.ring.value.set(S.ring, S.ringK + (box.visible || cake.visible ? 0.10 : 0));

    const ck = cake.userData; cake.visible = S.cake > 0.02;
    if (cake.visible) {
      cake.rotation.y = pointer.sx * 0.12 + Math.sin(time.value * 0.25) * 0.05; cake.position.y = Math.sin(time.value * 1.1) * 0.03 - 0.02;
      const n = ck.lit.reduce((a, b) => a + b, 0) / 5; ck.lamp.intensity += (n * 26 * S.lamp * (0.94 + 0.06 * Math.sin(time.value * 13) * Math.sin(time.value * 7.3)) - ck.lamp.intensity) * Math.min(1, dt * 9);
      ck.wind.value *= Math.pow(0.02, dt);
    }
    for (let i = pending.length - 1; i >= 0; i--) if (time.value >= pending[i].at) { flash = 1; flashColor.copy(pending[i].color); pending.splice(i, 1); }
    flash *= Math.pow(0.06, dt); burst.color.copy(flashColor); burst.intensity = flash * 190; sky.userData.dome.material.uniforms.flash.value.copy(flashColor).multiplyScalar(flash * 0.07);
  }

  const mirror = water.onBeforeRender;
  water.onBeforeRender = function (...a) { if (frameNo % skip === 0) mirror.apply(water, a); };
  function render() { frameNo++; renderer.render(scene, camera); }

  // Téléphone lent : on baisse d'abord la finesse, puis la fréquence du reflet.
  let slow = 0, seen = 0;
  function adapt(ms) {
    if (ms > 200) return; seen++; slow += ms; if (seen < 45) return;
    const avg = slow / seen; seen = slow = 0;
    if (avg > 23 && ratio > 0.8) { ratio = Math.max(0.75, ratio * 0.82); resize(); } else if (avg > 23 && skip < 3) skip++;
  }

  // Bougies : position à l'écran, pour souffler au doigt.
  const v = new THREE.Vector3();
  const flames = () => cake.userData.tips.map((t) => { v.copy(t); v.y += 0.13; cake.localToWorld(v).project(camera); return { x: (v.x * 0.5 + 0.5) * W, y: (-v.y * 0.5 + 0.5) * H }; });
  const reach = () => Math.max(26, (0.24 / fit(1, 0.0001)) * W * 0.5);
  function blow(i, wind = 0) { const c = cake.userData; if (!c.lit[i]) return false; c.lit[i] = 0; c.litAttr.needsUpdate = true; c.off.value[i] = time.value; c.wind.value = wind; return true; }
  function relight() { const c = cake.userData; c.lit.fill(1); c.litAttr.needsUpdate = true; c.off.value.fill(-99); }
  const shadows = (always) => { renderer.shadowMap.autoUpdate = always; renderer.shadowMap.needsUpdate = true; };
  const party = (on) => { fire.visible = confetti.visible = on; if (on) confetti.userData.uniforms.start.value = time.value; else { fire.userData.clear(); pending.length = 0; flash = 0; } };

  resize(); shadows(true);
  // Compilé avant d'être montré : d'abord le cadeau (visible tout de suite),
  // puis le reste pendant que la personne le regarde. Pas d'à-coup ensuite.
  const compile = async (list) => { for (const o of list) try { await renderer.compileAsync(o, camera, scene); } catch (_) {} };
  const ready = async () => { await compile([sky, hills, water, box]); update(0.001); render(); };
  const rest = async () => {
    const list = [lanterns, sparks, cake, fire, confetti]; await compile(list);
    // Un premier dessin hors champ envoie géométries et textures à la carte.
    list.forEach((o) => { o.visible = true; }); cake.position.y = -300; cake.traverse((o) => { o.frustumCulled = false; }); render(); cake.position.y = 0; list.forEach((o) => { o.visible = false; });
  };
  return { S, P, pointer, resize, name, update, render, adapt, flames, reach, blow, relight, shadows, party, shoot, ready, rest, lit: () => cake.userData.lit, info: renderer.info, renderer, get quality() { return [ratio, skip]; } };
}
