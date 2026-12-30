// Rendu des images 3D de la présentation de l'app (voir onboarding.mjs) :
// le même monde que la surprise, photographié.
import * as THREE from 'three';
import { PALETTES, color, time, makeSky, makeHills, makeWater, makeLanterns } from '../surprise/world.js';
import { makeEnvironment, makeGift, makeCake } from '../surprise/things.js';

const shot = (canvas, q) => canvas.toDataURL('image/webp', q);
function lights(scene, P) {
  const key = new THREE.DirectionalLight('#ffe6c4', 2.6); key.position.set(-4, 8, 6); key.castShadow = true; key.shadow.mapSize.set(2048, 2048); key.shadow.radius = 5; key.shadow.bias = -0.0006; key.shadow.normalBias = 0.02;
  Object.assign(key.shadow.camera, { left: -3, right: 3, top: 4, bottom: -2, near: 1, far: 20 });
  const rim = new THREE.DirectionalLight(P.horizon, 3); rim.position.set(5, 4, -7); scene.add(key, rim);
}
function studio(P, size) {
  const r = new THREE.WebGLRenderer({ alpha: true, antialias: true, preserveDrawingBuffer: true }); r.setPixelRatio(1); r.setSize(size, size);
  r.toneMapping = THREE.ACESFilmicToneMapping; r.toneMappingExposure = 1.14; r.shadowMap.enabled = true; r.shadowMap.type = THREE.PCFShadowMap; r.setClearColor(0, 0);
  const scene = new THREE.Scene(), cam = new THREE.PerspectiveCamera(30, 1, 0.1, 60); scene.environment = makeEnvironment(r, P); scene.environmentIntensity = 1; lights(scene, P);
  return { r, scene, cam };
}

// Le gâteau, de -half à +half degrés. Les flammes sont peintes par l'app.
window.cake = async (mood, size, count, half, q) => {
  const P = PALETTES[mood], { r, scene, cam } = studio(P, size), cake = makeCake(P), out = []; scene.add(cake);
  cake.traverse((o) => { if (o.material?.isShaderMaterial) o.visible = false; }); cake.userData.lamp.intensity = 16;
  cam.position.set(0, 3.0, 7.6); cam.lookAt(0, 1.45, 0); const tips = [];
  for (let i = 0; i < count; i++) { cake.rotation.y = THREE.MathUtils.degToRad(-half + (2 * half * i) / (count - 1)); r.render(scene, cam); out.push(shot(r.domElement, q)); tips.push(cake.userData.tips.map((t) => { const p = t.clone().applyMatrix4(cake.matrixWorld).project(cam); return [+((p.x + 1) / 2).toFixed(4), +((1 - p.y) / 2).toFixed(4)]; })); }
  r.dispose(); return { out, tips };
};

// Le cadeau : le couvercle s'envole.
window.gift = async (mood, size, count, q) => {
  const P = PALETTES[mood], { r, scene, cam } = studio(P, size), g = makeGift(P), out = []; scene.add(g);
  const inner = new THREE.PointLight(P.spark, 0, 6, 1.2); inner.position.set(0, 1.5, 0); scene.add(inner);
  cam.position.set(0, 2.7, 8.6); cam.lookAt(0, 1.75, 0);
  for (let i = 0; i < count; i++) {
    const t = i / (count - 1), sh = t < 0.35 ? Math.sin(t / 0.35 * Math.PI) : 0, k = Math.max(0, (t - 0.35) / 0.65), e = 1 - Math.pow(1 - k, 2.2), { lid } = g.userData;
    g.rotation.y = 0.55 + 0.16 * Math.sin(t * Math.PI * 2 / 0.35) * sh; g.rotation.z = 0.07 * Math.sin(t * Math.PI * 4 / 0.35) * sh; g.scale.set(1 + 0.05 * sh, 1 - 0.07 * sh, 1 + 0.05 * sh);
    lid.position.set(e * 0.95, 1.42 + e * 1.15, -e * 0.75); lid.rotation.set(-e * 0.45, e * 0.4, -e * 0.62); inner.intensity = e * 30;
    r.render(scene, cam); out.push(shot(r.domElement, q));
  }
  r.dispose(); return { out };
};

// Une lanterne de papier, détourée.
window.lantern = async (mood, size, q) => {
  const P = PALETTES[mood], { r, scene, cam } = studio(P, size), l = makeLanterns(P, 1), a = l.geometry?.attributes ?? l.children.find((c) => c.geometry).geometry.attributes, out = [];
  a.base.setXYZ(0, 0, 6, 0); a.seed.setXYZW(0, 0, 0.5, 0.5, 0); a.size.setX(0, 1); l.userData.uniforms.uRelease.value = 1; time.value = 0; scene.add(l);
  cam.position.set(0, 4.7, 7); cam.lookAt(0.0, 4.7, 0.6); 
  for (const hex of P.paper) { color(hex).toArray(a.tint.array, 0); a.tint.needsUpdate = true; r.render(scene, cam); out.push(shot(r.domElement, q)); }
  r.dispose(); return { out };
};

// Les décors, plus larges que l'écran pour glisser sous le doigt.
window.plate = async (o) => {
  const P = { ...PALETTES[o.mood], ...o.P }, r = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); r.setPixelRatio(1); r.setSize(o.w, o.h); r.toneMapping = THREE.ACESFilmicToneMapping; r.toneMappingExposure = o.exposure || 1.2;
  const scene = new THREE.Scene(), cam = new THREE.PerspectiveCamera(o.fov || 50, o.w / o.h, 0.1, 400), sky = makeSky(P), hills = makeHills(P), water = makeWater(P, 1024), lan = makeLanterns(P, o.lanterns || 200);
  sky.userData.stars.material.uniforms.dpr.value = o.h / 850; time.value = o.time || 4; lan.userData.uniforms.uRelease.value = o.lanterns ? 1 : 0; lan.visible = !!o.lanterns; hills.position.x = o.shift || 0;
  scene.add(sky, hills, water, lan); cam.position.set(...o.pos); cam.lookAt(...o.look); sky.position.copy(cam.position); sky.position.y = 0;
  await new Promise((f) => setTimeout(f, 300)); r.render(scene, cam); r.render(scene, cam); const out = [shot(r.domElement, o.q || 0.9)]; r.dispose(); return { out };
};
