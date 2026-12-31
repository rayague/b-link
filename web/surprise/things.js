// Le cadeau et le gâteau : volumes arrondis et brillants, dans le même
// esprit que les avatars.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { color, time } from './world.js';

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const lathe = (pts, seg = 64) => new THREE.LatheGeometry(pts.map(([x, y]) => new THREE.Vector2(x, y)), seg);

// Studio de reflets : ce que l'on voit dans le vernis des objets.
export function makeEnvironment(renderer, P) {
  const s = new THREE.Scene(), pm = new THREE.PMREMGenerator(renderer);
  s.add(new THREE.Mesh(new THREE.SphereGeometry(20, 16, 12), new THREE.MeshBasicMaterial({ side: THREE.BackSide, color: color(P.sky).multiplyScalar(0.75) })));
  const panel = (hex, k, w, h, x, y, z) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: color(hex).multiplyScalar(k), side: THREE.DoubleSide })); m.position.set(x, y, z); m.lookAt(0, 0, 0); s.add(m); };
  panel('#fff1dc', 9, 6, 4, -7, 8, 6); panel(P.horizon, 5, 5, 9, 10, 2, -3); panel('#cfd8ff', 4, 3, 8, -10, 1, -4); panel(P.paper[0], 3.2, 14, 2.5, 0, -3, 9); panel('#ffffff', 5, 2, 2, 5, 9, 3);
  const t = pm.fromScene(s, 0.035).texture; pm.dispose();
  s.traverse((o) => { if (o.isMesh) { o.geometry.dispose(); o.material.dispose(); } });
  return t;
}
const gloss = (hex, o = {}) => new THREE.MeshPhysicalMaterial({ color: color(hex), roughness: 0.38, clearcoat: 0.8, clearcoatRoughness: 0.16, ...o });

// Matière plus simple pour ce qui est petit ou mat : moins de calcul.
const satin = (hex, o = {}) => new THREE.MeshStandardMaterial({ color: color(hex), roughness: 0.42, ...o });

// Ruban : une bande souple le long d'une courbe, avec une épaisseur.
function ribbon(points, width, thick = 0.035, seg = 40, taper = () => 1) {
  const curve = new THREE.CatmullRomCurve3(points), pos = [], idx = [], ring = 10;
  for (let i = 0; i <= seg; i++) {
    const u = i / seg, p = curve.getPoint(u), t = curve.getTangent(u), side = V(0, 0, 1), n = V(0, 0, 0).crossVectors(t, side).normalize(), w = width * taper(u) / 2;
    for (let j = 0; j < ring; j++) { const a = (j / ring) * Math.PI * 2, c = Math.cos(a), s = Math.sin(a); const x = Math.sign(c) * Math.pow(Math.abs(c), 0.45) * w, y = Math.sign(s) * Math.pow(Math.abs(s), 0.7) * thick;
      pos.push(p.x + n.x * y + side.x * x, p.y + n.y * y + side.y * x, p.z + n.z * y + side.z * x); }
    if (i < seg) for (let j = 0; j < ring; j++) { const a = i * ring + j, b = i * ring + ((j + 1) % ring); idx.push(a, b, a + ring, b, b + ring, a + ring); }
  }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx); g.computeVertexNormals();
  return g;
}

export function makeGift(P) {
  const g = new THREE.Group(), box = gloss(P.box), side = gloss(P.box2), silk = gloss(P.ribbon, { roughness: 0.28, metalness: 0.12 });
  const add = (parent, geo, mat, x = 0, y = 0, z = 0) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); m.castShadow = m.receiveShadow = true; parent.add(m); return m; };
  add(g, new RoundedBoxGeometry(1.72, 1.35, 1.72, 6, 0.13), side, 0, 0.7, 0);
  add(g, new RoundedBoxGeometry(0.36, 1.36, 1.76, 4, 0.05), silk, 0, 0.7, 0); add(g, new RoundedBoxGeometry(1.76, 1.36, 0.36, 4, 0.05), silk, 0, 0.7, 0);
  const lid = new THREE.Group(); lid.position.y = 1.42; g.add(lid);
  add(lid, new RoundedBoxGeometry(1.94, 0.42, 1.94, 6, 0.13), box);
  add(lid, new RoundedBoxGeometry(0.38, 0.44, 1.98, 4, 0.06), silk); add(lid, new RoundedBoxGeometry(1.98, 0.44, 0.38, 4, 0.06), silk);
  const bow = new THREE.Group(); bow.position.y = 0.22; lid.add(bow);
  const loop = ribbon([V(0, 0.04, 0), V(0.34, 0.36, 0), V(0.78, 0.55, 0), V(0.98, 0.30, 0), V(0.72, 0.06, 0), V(0.30, 0.04, 0), V(0, 0.05, 0)], 0.40, 0.03, 48, (u) => 0.55 + 0.6 * Math.sin(u * Math.PI));
  const tail = ribbon([V(0, 0.05, 0), V(0.32, 0.10, 0), V(0.66, 0.03, 0), V(0.98, 0.10, 0)], 0.32, 0.025, 24, (u) => 0.6 + 0.4 * u);
  for (const [geo, ys] of [[loop, [0.35, -0.75, Math.PI + 0.35, Math.PI - 0.75]], [tail, [1.25, Math.PI + 1.05]]]) for (const y of ys) { const m = add(bow, geo, silk); m.rotation.y = y; }
  const knot = add(bow, new THREE.SphereGeometry(0.17, 24, 16), silk, 0, 0.13, 0); knot.scale.set(1, 0.85, 1);
  // Lumière qui s'échappe quand le couvercle s'ouvre.
  const beam = new THREE.Mesh(new THREE.CylinderGeometry(2.5, 0.62, 11, 48, 1, true), new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending, uniforms: { k: { value: 0 }, c: { value: color(P.spark) }, uTime: time },
    vertexShader: 'varying vec2 u; varying float f; void main(){ u=uv; vec4 v=modelViewMatrix*vec4(position,1.); f=abs(dot(normalize(normalMatrix*normal),normalize(-v.xyz))); gl_Position=projectionMatrix*v; }',
    fragmentShader: `varying vec2 u; varying float f; uniform float k,uTime; uniform vec3 c; void main(){ float r=.7+.3*sin(u.x*44.+uTime*.7)*sin(u.x*19.-uTime*.4); gl_FragColor=vec4(c*pow(1.-u.y,2.6)*f*f*f*r*k*.55,1.);
      #include <tonemapping_fragment>
      #include <colorspace_fragment>
      }`,
  }));
  beam.position.y = 6.6; beam.visible = false; beam.renderOrder = 7; g.add(beam);
  g.userData = { lid, bow, beam };
  return g;
}

// Glaçage : une nappe qui couvre le dessus et coule sur le bord.
function icing(r, y, drop, seed) {
  const U = 144, W = 16, pos = [], idx = [], T = 0.05;
  for (let i = 0; i <= U; i++) {
    const a = (i / U) * Math.PI * 2, s = Math.sin(a), c = Math.cos(a);
    const w = 0.5 + 0.5 * Math.sin(a * 11 + seed); const len = drop * (0.32 + 0.68 * Math.pow(w, 1.6) * (0.62 + 0.38 * Math.sin(a * 3 + seed * 2.3)));
    for (let j = 0; j <= W; j++) {
      const v = j / W; let R, Y;
      if (v < 0.3) { R = (r - 0.09) * (v / 0.3); Y = y + T; }
      else if (v < 0.5) { const k = ((v - 0.3) / 0.2) * Math.PI / 2; R = r - 0.09 + (0.09 + T) * Math.sin(k); Y = y - 0.09 + (0.09 + T) * Math.cos(k); }
      else { const k = (v - 0.5) / 0.5, e = Math.pow(k, 0.9); Y = y - 0.09 - len * e; R = r + T * (k > 0.72 ? Math.sqrt(Math.max(0, 1 - Math.pow((k - 0.72) / 0.28, 2))) * 1.25 + 0 : 1 + 0.25 * (k / 0.72)) - (k > 0.99 ? 0.02 : 0); }
      pos.push(s * R, Y, c * R);
    }
    if (i < U) for (let j = 0; j < W; j++) { const p = i * (W + 1) + j, q = p + W + 1; idx.push(p, p + 1, q, p + 1, q + 1, q); }
  }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx); g.computeVertexNormals();
  // Couture : mêmes normales au premier et au dernier méridien.
  const n = g.attributes.normal; for (let j = 0; j <= W; j++) { const b = U * (W + 1) + j, m = V(n.getX(j) + n.getX(b), n.getY(j) + n.getY(b), n.getZ(j) + n.getZ(b)).normalize(); n.setXYZ(j, m.x, m.y, m.z); n.setXYZ(b, m.x, m.y, m.z); }
  return g;
}
const tier = (r, h) => lathe([[0, 0], [r - 0.05, 0], [r - 0.015, 0.015], [r, 0.05], [r, h - 0.1], [r - 0.03, h - 0.03], [r - 0.1, h], [0, h]], 96);

// Rosace de crème : poche à douille cannelée, en spirale.
function dollop() {
  const A = 28, H = 9, pos = [], idx = [];
  for (let j = 0; j <= H; j++) { const v = j / H, R = Math.pow(1 - v, 0.75) * (0.92 + 0.35 * Math.sin(v * Math.PI)), y = v * 1.25;
    for (let i = 0; i <= A; i++) { const a = (i / A) * Math.PI * 2, r = R * (1 + 0.17 * Math.cos(a * 7 + v * 5.5)); pos.push(Math.sin(a) * r, y, Math.cos(a) * r); }
    if (j < H) for (let i = 0; i < A; i++) { const p = j * (A + 1) + i, q = p + A + 1; idx.push(p, p + 1, q, p + 1, q + 1, q); } }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx); g.computeVertexNormals(); return g;
}

export function makeCake(P) {
  const g = new THREE.Group(), M = new THREE.Matrix4(), Q = new THREE.Quaternion(), UP = V(0, 1, 0);
  const add = (geo, mat, y = 0) => { const m = new THREE.Mesh(geo, mat); m.position.y = y; m.castShadow = m.receiveShadow = true; g.add(m); return m; };
  const many = (geo, mat, list) => { const m = new THREE.InstancedMesh(geo, mat, list.length); list.forEach(([x, y, z, s, ry = 0, c, q], i) => { M.compose(V(x, y, z), q || Q.setFromAxisAngle(UP, ry), Array.isArray(s) ? V(...s) : V(s, s, s)); m.setMatrixAt(i, M); if (c) m.setColorAt(i, color(c)); }); m.castShadow = m.receiveShadow = true; g.add(m); return m; };
  const around = (n, r, y, s, off = 0) => Array.from({ length: n }, (_, i) => { const a = ((i + off) / n) * Math.PI * 2; return [Math.sin(a) * r, y, Math.cos(a) * r, s, a]; });
  const cream = satin(P.cream, { roughness: 0.46 }), cream2 = satin(P.cream2);
  const glaze = gloss(P.icing, { roughness: 0.16, clearcoat: 1, clearcoatRoughness: 0.05 }), gold = satin('#ffcf7d', { metalness: 0.75, roughness: 0.26 });

  // Présentoir
  add(lathe([[0, 0], [0.62, 0], [0.66, 0.03], [0.6, 0.07], [0.24, 0.12], [0.17, 0.2], [0.17, 0.28], [0.3, 0.34], [1.68, 0.38], [1.78, 0.44], [1.8, 0.5], [1.76, 0.52], [1.66, 0.47], [0, 0.46]], 80), gold);
  const y0 = 0.47, h1 = 0.86, h2 = 0.66, r1 = 1.32, r2 = 0.86, y1 = y0 + h1, top = y1 + h2;
  add(tier(r1, h1), cream, y0); add(tier(r2, h2), cream, y1);
  add(icing(r1, y1, 0.44, 0.6), glaze); add(icing(r2, top, 0.34, 2.1), glaze);
  const swirl = dollop();
  many(swirl, cream, around(26, r1 + 0.03, y0 - 0.02, 0.135)); many(swirl, cream2, around(18, r2 + 0.04, y1 + 0.03, 0.115, 0.5));
  many(swirl, cream, around(10, r1 - 0.2, y1 + 0.04, 0.17)); many(swirl, cream, around(9, r2 - 0.17, top + 0.04, 0.12, 0.5));
  // Cerises, une rosace sur deux
  const berries = around(10, r1 - 0.2, y1 + 0.27, 0.115).filter((_, i) => i % 2 === 0);
  many(new THREE.SphereGeometry(1, 24, 16), satin('#d3122e', { roughness: 0.12 }), berries);
  many(new THREE.CylinderGeometry(0.008, 0.012, 0.24, 6).translate(0.02, 0.2, 0).rotateZ(-0.22), satin('#4f7a3a'), berries.map(([x, y, z, , a]) => [x, y, z, 1, a]));
  // Perles sucrées sur les flancs
  const beads = []; for (let i = 0; i < 90; i++) { const low = i % 3 > 0, a = i * 2.39996 * (low ? 1 : 1.13), r = (low ? r1 : r2) + 0.008, y = low ? y0 + 0.16 + ((i * 0.618) % 1) * 0.27 : y1 + 0.13 + ((i * 0.618) % 1) * 0.2; beads.push([Math.sin(a) * r, y, Math.cos(a) * r, 0.024 + 0.012 * ((i * 0.37) % 1), 0, P.party[i % P.party.length]]); }
  many(new THREE.SphereGeometry(1, 8, 6), satin('#ffffff', { roughness: 0.2 }), beads);

  // Bougies torsadées
  const cv = document.createElement('canvas'); cv.width = cv.height = 64; const x = cv.getContext('2d'); x.fillStyle = '#ffffff'; x.fillRect(0, 0, 64, 64); x.fillStyle = P.party[0]; for (let i = -1; i < 2; i++) { x.beginPath(); x.moveTo(0, i * 64 + 64); x.lineTo(64, i * 64); x.lineTo(64, i * 64 + 30); x.lineTo(0, i * 64 + 94); x.fill(); }
  const stripes = new THREE.CanvasTexture(cv); stripes.colorSpace = THREE.SRGBColorSpace; stripes.wrapS = stripes.wrapT = THREE.RepeatWrapping; stripes.repeat.set(1, 3); stripes.anisotropy = 4;
  const wax = satin('#ffffff', { map: stripes, roughness: 0.3, emissive: color('#ffb060'), emissiveIntensity: 0.14 }), H = 0.62;
  const spots = [[-0.5, 0.05], [-0.26, 0.3], [0, 0.02], [0.27, 0.31], [0.5, 0.05]].map(([a, b]) => [a, top + 0.05, b]);
  many(new THREE.CapsuleGeometry(0.047, H - 0.09, 6, 18).translate(0, H / 2, 0), wax, spots.map((p) => [...p, 1]));
  many(new THREE.CylinderGeometry(0.008, 0.01, 0.1, 6).translate(0, H + 0.04, 0), satin('#2a1c18', { roughness: 1 }), spots.map((p) => [...p, 1]));

  const lit = new Float32Array(5).fill(1), litAttr = new THREE.InstancedBufferAttribute(lit, 1).setUsage(THREE.DynamicDrawUsage);
  const tips = spots.map(([a, b, c]) => V(a, b + H + 0.07, c));
  const quad = (size, frag, order, over = {}) => { const q = new THREE.InstancedBufferGeometry().copy(new THREE.PlaneGeometry(1, 1).translate(0, size[2], 0)); q.instanceCount = 5; q.setAttribute('tip', new THREE.InstancedBufferAttribute(new Float32Array(tips.flatMap((t) => t.toArray())), 3)); q.setAttribute('lit', litAttr);
    const m = new THREE.Mesh(q, new THREE.ShaderMaterial({ transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, uniforms: { uTime: time, wind, size: { value: new THREE.Vector2(size[0], size[1]) } }, ...over,
      vertexShader: `attribute vec3 tip; attribute float lit; uniform float uTime,wind; uniform vec2 size; varying vec2 u; varying float l,s; void main(){ u=uv; l=lit; s=tip.x*13.; vec4 v=modelViewMatrix*vec4(tip,1.); float f=sin(uTime*9.+s)*.6+sin(uTime*17.3+s*2.)*.4; vec2 p=position.xy*size*vec2(1.,(1.+f*.07)*(.35+.65*lit)); p.x+=(f*.05+wind)*max(0.,p.y)*1.1; v.xy+=p; v.z+=.03; gl_Position=projectionMatrix*v; }`,
      fragmentShader: `uniform float uTime; varying vec2 u; varying float l,s; void main(){ float cover=0.; ${frag}
      #include <tonemapping_fragment>
      #include <colorspace_fragment>
      gl_FragColor.a=${order === 9 ? 'cover' : '1.'}; }` })); m.frustumCulled = false; m.renderOrder = order; g.add(m); return m; };
  const wind = { value: 0 };
  quad([2.0, 2.0, 0.06], 'float r=length(u-.5)*2.; gl_FragColor=vec4(vec3(1.,.55,.20)*pow(max(0.,1.-r),2.8)*.15*l*(.92+.08*sin(uTime*11.+s)),1.);', 8);
  quad([0.24, 0.44, 0.42], `vec2 p=u; p.x+=sin(p.y*6.-uTime*7.+s)*.05*p.y; float y=p.y; float w=.36*pow(max(y,0.),.45)*pow(max(1.-y,0.),.85)*1.55; float d=abs(p.x-.5)/max(w,.001);
      float b=smoothstep(1.,.35,d); vec3 c=mix(vec3(1.,.20,.01),vec3(1.,.44,.04),smoothstep(1.,.35,d+y*.3)); c=mix(c,vec3(1.,.82,.42),smoothstep(.62,.05,d+abs(y-.30)*1.25)); c=mix(vec3(.20,.18,.55),c,smoothstep(.0,.13,y)); gl_FragColor=vec4(c*b*1.5*l,1.); cover=b*b*l;`, 9, { blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor }); // opaque au cœur : sa couleur ne dépend pas du décor
  // Fumée
  const smoke = new THREE.BufferGeometry(), N = 5 * 26, sp = new Float32Array(N * 3), sd = new Float32Array(N * 3); for (let i = 0; i < N; i++) { tips[i % 5].toArray(sp, i * 3); sd.set([i % 5, Math.random(), Math.random()], i * 3); }
  smoke.setAttribute('position', new THREE.BufferAttribute(sp, 3)); smoke.setAttribute('seed', new THREE.BufferAttribute(sd, 3)); const off = { value: new Array(5).fill(-99) }, vh = { value: 800 };
  const puffs = new THREE.Points(smoke, new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: { uTime: time, off, vh },
    vertexShader: 'attribute vec3 seed; uniform float uTime,vh,off[5]; varying float a; void main(){ float t=uTime-off[int(seed.x+.5)]-seed.y*.8; vec3 p=position; float k=max(t,0.); p.y+=k*.55; p.x+=sin(k*2.6+seed.x*2.)*.10*k+(seed.z-.5)*.10*k; p.z+=cos(k*2.1)*.05*k; a=t<0.?0.:.26*smoothstep(0.,.15,t)*max(0.,1.-t/2.6); vec4 v=modelViewMatrix*vec4(p,1.); gl_Position=projectionMatrix*v; gl_PointSize=(.05+k*.16)*projectionMatrix[1][1]*vh*.5/-v.z*1.8; }',
    fragmentShader: 'varying float a; void main(){ float r=length(gl_PointCoord-.5)*2.; gl_FragColor=vec4(vec3(.62,.64,.74),a*pow(max(0.,1.-r),1.6)); }' }));
  puffs.frustumCulled = false; puffs.renderOrder = 10; g.add(puffs);
  const lamp = new THREE.PointLight('#ffa552', 0, 11, 1.4); lamp.position.set(0, top + 1.15, 1.1); g.add(lamp);
  g.userData = { lit, litAttr, tips, wind, off, vh, lamp, top };
  return g;
}
