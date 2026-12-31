// Le ciel, l'eau, les lanternes et les lucioles. Tout ce qui est nombreux
// est animé par la carte graphique (un seul appel de dessin par famille).
import * as THREE from 'three';
import { Reflector } from 'three/addons/objects/Reflector.js';

export const PALETTES = {
  classic: { zenith: '#050818', sky: '#1a2256', horizon: '#6a5f9c', water: '#070b20', paper: ['#ff9a3c', '#ffc069', '#ff7a45'], spark: '#ffd48a', box: '#3f55c8', box2: '#2b3b9a', ribbon: '#ffc24d', cream: '#fff3dc', cream2: '#ffe2ad', icing: '#4358cf', party: ['#ffd27a', '#8fa6ff', '#ffffff', '#ff8f6b', '#79d2ff'] },
  romantic: { zenith: '#14041a', sky: '#54164f', horizon: '#d0658a', water: '#1a0618', paper: ['#ff6f91', '#ffa08c', '#ff4f7b'], spark: '#ffe0d6', box: '#e2336c', box2: '#ad1d4e', ribbon: '#ffd9e2', cream: '#fff0f3', cream2: '#ffc4d3', icing: '#d92f66', party: ['#ff7fa6', '#ffd0dc', '#ffffff', '#ffd27a', '#ff4d86'] },
  family: { zenith: '#0d0820', sky: '#54265c', horizon: '#e97b66', water: '#140a16', paper: ['#ffa02e', '#ffcf6a', '#ff7b2e'], spark: '#ffdf9a', box: '#ef8a22', box2: '#bf5f0c', ribbon: '#fff0cf', cream: '#fff4e0', cream2: '#ffd595', icing: '#d9661a', party: ['#ffc95e', '#ff8b4d', '#ffffff', '#ffe7b0', '#7fdca0'] },
  friends: { zenith: '#070420', sky: '#2a1c6e', horizon: '#4a93b8', water: '#070620', paper: ['#a88bff', '#5fe3cf', '#ff86d0'], spark: '#d6fff4', box: '#7650f5', box2: '#5231c4', ribbon: '#6ff0d8', cream: '#f6f0ff', cream2: '#d3c1ff', icing: '#6b45ee', party: ['#74f2dc', '#b195ff', '#ffffff', '#ffd45e', '#ff7fd2'] },
};
export const color = (hex) => new THREE.Color(hex);
const OUT = '\n#include <tonemapping_fragment>\n#include <colorspace_fragment>\n';
const rand = (a, b) => a + Math.random() * (b - a);

// Temps partagé par tous les matériaux.
export const time = { value: 0 };

export function makeSky(P) {
  const group = new THREE.Group();
  const dome = new THREE.Mesh(new THREE.SphereGeometry(150, 32, 24), new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false, depthTest: false,
    uniforms: { zenith: { value: color(P.zenith) }, sky: { value: color(P.sky) }, horizon: { value: color(P.horizon) }, uTime: time, flash: { value: color('#000000') } },
    vertexShader: 'varying vec3 d; void main(){ d = normalize(position); gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.); }',
    fragmentShader: `varying vec3 d; uniform vec3 zenith, sky, horizon, flash; uniform float uTime;
      float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
      float n(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
      float fbm(vec2 p){ return n(p)*.5+n(p*2.1+3.)*.27+n(p*4.3+7.)*.15+n(p*8.7)*.08; }
      void main(){ vec3 v=normalize(d); float y=max(v.y,0.);
        vec3 c=mix(horizon*.85,sky,smoothstep(0.,.22,y)); c=mix(c,zenith,smoothstep(.12,.75,y));
        // Voie lactée : une bande de poussière lumineuse, en biais.
        float a=v.x*.55+v.y*.8-.42; float band=exp(-a*a*9.); float dust=fbm(vec2(v.x*3.+v.z,v.y*4.)*2.2);
        c+=sky*band*pow(dust,2.2)*2.6;
        // Brume basse, qui avance lentement.
        float mist=fbm(vec2(atan(v.x,-v.z)*5.+uTime*.008,y*16.)); c+=horizon*mist*exp(-y*13.)*.42;
        c+=flash*(.25+.75*exp(-y*2.));
        // Grain léger : pas de bandes dans les dégradés.
        c+=(h(gl_FragCoord.xy)-.5)/160.;
        gl_FragColor=vec4(c,1.);${OUT}}`,
  }));
  dome.renderOrder = -10;
  group.add(dome);

  const N = 1500, pos = new Float32Array(N * 3), seed = new Float32Array(N * 2);
  for (let i = 0; i < N; i++) {
    const y = Math.pow(Math.random(), 0.8) * 0.97 + 0.03, a = rand(0, Math.PI * 2), r = Math.sqrt(1 - y * y);
    pos.set([Math.cos(a) * r * 140, y * 140, Math.sin(a) * r * 140], i * 3);
    seed.set([Math.random() * 6.28, Math.pow(Math.random(), 7)], i * 2);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('seed', new THREE.BufferAttribute(seed, 2));
  const stars = new THREE.Points(g, new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, depthTest: false, blending: THREE.AdditiveBlending,
    uniforms: { uTime: time, dpr: { value: 1 } },
    vertexShader: `attribute vec2 seed; uniform float uTime, dpr; varying float a; varying float big;
      void main(){ vec4 p=modelViewMatrix*vec4(position,1.); gl_Position=projectionMatrix*p; big=seed.y;
        a=(.35+.65*seed.y)*(.65+.35*sin(uTime*(.5+seed.x*.35)+seed.x*9.))*smoothstep(2.,26.,position.y);
        gl_PointSize=(1.7+seed.y*9.)*dpr; }`,
    fragmentShader: `varying float a; varying float big; void main(){ vec2 q=gl_PointCoord-.5; float r=length(q)*2.;
        float core=smoothstep(mix(1.,.28,big),0.,r); float ray=big*.5*smoothstep(.09,0.,min(abs(q.x),abs(q.y)))*smoothstep(1.,0.,r);
        gl_FragColor=vec4(vec3(.92,.94,1.)*(core+ray)*a,1.);${OUT}}`,
  }));
  stars.renderOrder = -9;
  group.add(stars);
  group.userData = { dome, stars };
  return group;
}

// Collines en contre-jour : trois plans, la parallaxe donne la distance.
export function makeHills(P) {
  const group = new THREE.Group();
  [[-105, 21, 0.5, 3.1], [-78, 13, 0.28, 11.7], [-58, 7.5, 0.1, 23.9]].forEach(([z, h, mix, s], i) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(420, h), new THREE.ShaderMaterial({
      transparent: true, depthWrite: false,
      uniforms: { a: { value: color(P.zenith).lerp(color(P.horizon), mix) }, b: { value: color(P.horizon).lerp(color(P.zenith), 0.25 + i * 0.12) }, s: { value: s } },
      vertexShader: 'varying vec2 u; void main(){ u=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: `varying vec2 u; uniform vec3 a,b; uniform float s;
        void main(){ float x=u.x*26.+s; float t=.52+.2*sin(x*.9)+.13*sin(x*2.3+1.)+.05*sin(x*6.1)+.012*sin(x*31.)+.008*sin(x*67.);
          float e=smoothstep(t+.012,t-.004,u.y); if(e<.01) discard; gl_FragColor=vec4(mix(b,a,smoothstep(0.,.75,u.y)),e);${OUT}}`,
    }));
    m.position.set(0, h / 2 - 0.4, z); m.renderOrder = -8 + i;
    group.add(m);
  });
  return group;
}

// L'eau : un vrai reflet de la scène, étiré et troublé par de petites vagues.
export function makeWater(P, res) {
  const w = new Reflector(new THREE.PlaneGeometry(420, 260), {
    textureWidth: res, textureHeight: res, clipBias: 0.002, multisample: 0,
    shader: {
      name: 'Eau',
      uniforms: { color: { value: null }, tDiffuse: { value: null }, textureMatrix: { value: null }, deep: { value: color(P.water) }, far: { value: color(P.horizon) }, uTime: { value: 0 }, ring: { value: new THREE.Vector2(0, 0) } },
      vertexShader: `uniform mat4 textureMatrix; varying vec4 vUv; varying vec3 w; void main(){ vUv=textureMatrix*vec4(position,1.); vec4 q=modelMatrix*vec4(position,1.); w=q.xyz; gl_Position=projectionMatrix*viewMatrix*q; }`,
      fragmentShader: `uniform sampler2D tDiffuse; uniform vec3 color, deep, far; uniform float uTime; uniform vec2 ring; varying vec4 vUv; varying vec3 w;
        vec2 wave(vec2 p,float t){ vec2 g=vec2(0.); float f=1.1,a=.5; mat2 r=mat2(.8,.6,-.6,.8);
          for(int i=0;i<5;i++){ g+=a*vec2(cos(p.x*f+t*1.1+p.y*.4),cos(p.y*f*1.3-t*.9+p.x*.3)); p=r*p+1.7; f*=1.75; a*=.56; t*=1.18; } return g; }
        void main(){ float dist=length(cameraPosition-w); vec2 n=wave(w.xz*.9,uTime*.8);
          float q=length(w.xz); n+=normalize(w.xz+1e-4)*ring.y*sin(q*7.-uTime*6.)*exp(-abs(q-ring.x)*.9)*2.2;
          vec2 uv=vUv.xy/vUv.w; vec2 amp=vec2(.010,.030)/(1.+dist*.018);
          vec3 c=vec3(0.); float s=0.;
          for(int i=-2;i<=2;i++){ float k=float(i); float g=exp(-k*k*.35); c+=texture2D(tDiffuse,uv+n*amp+vec2(0.,k*.011/(1.+dist*.01))).rgb*g; s+=g; } c/=s;
          vec3 v=normalize(cameraPosition-w); float fr=.30+.70*pow(1.-clamp(v.y+n.x*.02,0.,1.),3.);
          vec3 o=mix(deep*.7,c,fr*.86)+pow(max(0.,n.x*n.y),6.)*.02*far;
          o=mix(o,far*.42,smoothstep(45.,120.,dist)*.55);
          gl_FragColor=vec4(o,1.);${OUT}}`,
    },
  });
  w.rotation.x = -Math.PI / 2;
  return w;
}

// Lanternes de papier. Chacune sort du cadeau (uRelease 0 → 1), trouve sa
// place, puis monte doucement sans fin.
const FLOAT = `
  attribute vec3 base; attribute vec4 seed; uniform float uTime, uRelease, uRise, uPart;
  vec3 place(out float k){ float d=seed.x*.55; float t=clamp((uRelease-d)/.45,0.,1.); k=1.-pow(1.-t,3.);
    vec3 b=base; b.y=mod(base.y+uTime*(.10+.16*seed.y)+uRise*(.4+seed.y),30.)-1.5;
    b.x+=sin(uTime*(.18+.2*seed.z)+seed.w*6.28)*.7; b.z+=cos(uTime*(.15+.2*seed.y)+seed.w*6.28)*.6;
    vec3 o=vec3((seed.y-.5)*.8,1.3,(seed.z-.5)*.8); vec3 m=mix(o,b,k); m.x+=sin(k*3.14)*(seed.w-.5)*5.; m.y+=sin(k*3.14)*2.2;
    // Elles s'écartent pour laisser lire le prénom.
    m.x+=sign(b.x)*uPart*9.*smoothstep(-26.,-16.,b.z)*exp(-abs(b.x)*.09); return m; }
  float edge(vec3 p){ return smoothstep(-1.4,.4,p.y)*smoothstep(28.4,25.,p.y); }`;

export function makeLanterns(P, count) {
  const base = new Float32Array(count * 3), seed = new Float32Array(count * 4), tint = new Float32Array(count * 3), size = new Float32Array(count);
  const papers = P.paper.map(color);
  for (let i = 0; i < count; i++) {
    // Un couloir reste libre devant la caméra : le texte se lit toujours.
    let x, z; do { x = rand(-1, 1); x = Math.sign(x) * Math.pow(Math.abs(x), 0.8) * 26; z = rand(-46, 5); } while (z > -11 && Math.abs(x) < 2.6 + (z + 11) * 0.06);
    base.set([x, rand(0, 30), z], i * 3); seed.set([Math.random(), Math.random(), Math.random(), Math.random()], i * 4);
    papers[i % papers.length].toArray(tint, i * 3); size[i] = rand(0.55, 1.05);
  }
  const share = (g) => { for (const [k, a, n] of [['base', base, 3], ['seed', seed, 4], ['tint', tint, 3], ['size', size, 1]]) g.setAttribute(k, new THREE.InstancedBufferAttribute(a, n)); g.instanceCount = count; return g; };
  const uniforms = { uTime: time, uRelease: { value: 0 }, uRise: { value: 0 }, uPart: { value: 0 }, uDim: { value: 1 }, haze: { value: color(P.sky).lerp(color(P.horizon), 0.4) } };
  const profile = [[0.33, -0.56], [0.35, -0.55], [0.42, -0.38], [0.49, -0.12], [0.52, 0.12], [0.5, 0.34], [0.42, 0.5], [0.28, 0.6], [0.12, 0.645], [0, 0.65]].map(([a, b]) => new THREE.Vector2(a, b));
  const body = new THREE.Mesh(share(new THREE.InstancedBufferGeometry().copy(new THREE.LatheGeometry(profile, 14))), new THREE.ShaderMaterial({
    side: THREE.DoubleSide, uniforms,
    vertexShader: `${FLOAT} attribute vec3 tint; attribute float size; varying vec3 c, nn, vv; varying float y, ang, fade, far;
      void main(){ float k; vec3 p=place(k); float a=seed.w*6.28+uTime*.15*(seed.z-.5); float t=sin(uTime*.7+seed.x*9.)*.09;
        mat2 r=mat2(cos(a),-sin(a),sin(a),cos(a)); mat2 l=mat2(cos(t),-sin(t),sin(t),cos(t));
        vec3 q=position; vec3 n=normal; q.xz=r*q.xz; n.xz=r*n.xz; q.xy=l*q.xy; n.xy=l*n.xy;
        fade=edge(p)*step(.001,uRelease); q*=size*mix(.12,1.,k)*fade; vec4 v=viewMatrix*vec4(p+q,1.);
        c=tint; y=position.y; ang=atan(position.x,position.z); nn=normalize((viewMatrix*vec4(n,0.)).xyz); vv=normalize(-v.xyz); far=-v.z; gl_Position=projectionMatrix*v; }`,
    fragmentShader: `uniform float uTime, uDim; uniform vec3 haze; varying vec3 c, nn, vv; varying float y, ang, fade, far;
      void main(){ float h=(y+.56)/1.21; float in_=gl_FrontFacing?0.:1.;
        // La flamme est en bas : papier presque blanc près d'elle, puis sa teinte, puis plus sombre.
        float lamp=exp(-h*2.1); vec3 o=c*(.42+1.35*lamp)+vec3(1.,.72,.36)*pow(lamp,3.)*.9;
        float rib=abs(sin(ang*4.)); o*=.80+.20*smoothstep(0.,.28,rib); o*=.93+.07*sin(y*70.);
        float rim=pow(1.-abs(dot(nn,vv)),2.); o*=1.-.38*rim; o+=c*pow(rim,3.)*.25;
        o=mix(o,vec3(1.,.80,.46)*(1.2+1.3*lamp),in_); if(h<.035) o=c*.30;
        o=mix(o*uDim,haze*.8,smoothstep(16.,58.,far)*.62); gl_FragColor=vec4(o,1.);${OUT}}`,
  }));
  const halo = new THREE.Mesh(share(new THREE.InstancedBufferGeometry().copy(new THREE.PlaneGeometry(1, 1))), new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, uniforms,
    vertexShader: `${FLOAT} attribute vec3 tint; attribute float size; varying vec2 u; varying vec3 c; varying float f;
      void main(){ float k; vec3 p=place(k); vec4 v=viewMatrix*vec4(p+vec3(0.,-.18*size,0.),1.); v.xy+=position.xy*size*4.6*mix(.3,1.,k); u=uv-.5; c=tint;
        f=edge(p)*step(.001,uRelease)*(.88+.12*sin(uTime*5.+seed.x*40.)); gl_Position=projectionMatrix*v; }`,
    fragmentShader: `uniform float uDim; varying vec2 u; varying vec3 c; varying float f; void main(){ float r=length(u)*2.; float g=pow(max(0.,1.-r),2.6); gl_FragColor=vec4((c*.8+vec3(.2,.12,.04))*g*.42*f*uDim,1.);${OUT}}`,
  }));
  for (const m of [body, halo]) m.frustumCulled = false;
  halo.renderOrder = 4;
  const group = new THREE.Group(); group.add(body, halo); group.userData = { uniforms };
  return group;
}

// Lucioles : elles jaillissent du cadeau, flottent, puis écrivent le prénom.
export function makeSparks(P, count) {
  const seed = new Float32Array(count * 4), base = new Float32Array(count * 3), target = new Float32Array(count * 3);
  for (let i = 0; i < count; i++) { seed.set([Math.random(), Math.random(), Math.random(), Math.random()], i * 4); base.set([rand(-13, 13), rand(0.3, 22), rand(-20, 4)], i * 3); }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(base, 3)); g.setAttribute('seed', new THREE.BufferAttribute(seed, 4)); g.setAttribute('target', new THREE.BufferAttribute(target, 3));
  const uniforms = { uTime: time, uRelease: { value: 0 }, uGather: { value: 0 }, uFade: { value: 1 }, dpr: { value: 1 }, vh: { value: 800 }, origin: { value: new THREE.Vector3(0, 13.6, -14) }, scale: { value: 8 }, grain: { value: 0.004 }, a: { value: color(P.spark) }, b: { value: color(P.paper[0]) } };
  const pts = new THREE.Points(g, new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, uniforms,
    vertexShader: `attribute vec4 seed; attribute vec3 target; uniform float uTime,uRelease,uGather,uFade,dpr,vh,scale,grain; uniform vec3 origin,a,b; varying vec3 c; varying float g;
      void main(){ float t=clamp((uRelease-seed.x*.4)/.6,0.,1.); float k=1.-pow(1.-t,3.);
        vec3 p=position+vec3(sin(uTime*(.3+seed.y*.5)+seed.x*20.),sin(uTime*(.25+seed.z*.4)+seed.y*20.),cos(uTime*(.3+seed.w*.4)+seed.z*20.))*vec3(.9,.7,.9);
        vec3 o=vec3((seed.y-.5)*.7,1.3,(seed.z-.5)*.7); p=mix(o,p,k); p.y+=sin(k*3.14)*(1.+3.*seed.w);
        g=clamp((uGather-seed.x*.45)/.55,0.,1.); g=g*g*(3.-2.*g);
        vec3 q=origin+target*scale; q+=vec3(sin(uTime*1.3+seed.x*30.),cos(uTime*1.1+seed.y*30.),0.)*scale*.0022;
        // En route : une courbe, pas une ligne droite.
        vec3 w=vec3(sin(g*3.14)*(seed.y-.5)*9.,sin(g*3.14)*(seed.z-.3)*5.,sin(g*3.14)*(seed.w-.5)*7.); p=mix(p,q,g)+w;
        vec4 v=viewMatrix*vec4(p,1.); gl_Position=projectionMatrix*v;
        float s=mix(.055+.10*pow(seed.w,4.),scale*grain*mix(.75,1.35,seed.z*seed.z),g);
        gl_PointSize=min(s*projectionMatrix[1][1]*vh*.5/max(.6,-v.z)*3.2,90.*dpr);
        float tw=.55+.45*sin(uTime*(1.+seed.y*3.)+seed.z*40.); c=mix(b,a,mix(seed.y,.75+.25*seed.y,g))*mix(tw,.45+.75*tw*tw,g)*uFade*smoothstep(0.,.06,t)*mix(1.,.95,g); }`,
    fragmentShader: `varying vec3 c; varying float g; void main(){ float r=length(gl_PointCoord-.5)*2.; float core=smoothstep(.36,.10,r); float h=pow(max(0.,1.-r),2.4); vec3 k=c*(core*1.1+h*.5); vec3 l=c*c*vec3(1.5,1.05,.75)*core+c*c*c*h*.30; gl_FragColor=vec4(mix(k,l*2.,g),1.);${OUT}}`,
  }));
  pts.frustumCulled = false; pts.renderOrder = 5;
  // Lueur derrière le prénom.
  const glow = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.ShaderMaterial({ transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, uniforms: { c: { value: color(P.paper[0]) }, k: { value: 0 } },
    vertexShader: 'varying vec2 u; void main(){ u=uv-.5; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }', fragmentShader: `varying vec2 u; uniform vec3 c; uniform float k; void main(){ float r=length(u)*2.; gl_FragColor=vec4(c*pow(max(0.,1.-r),2.)*k,1.);${OUT}}` }));
  glow.position.copy(uniforms.origin.value); glow.position.z -= 0.5; glow.renderOrder = 3;
  pts.userData = { uniforms, count, ratio: 0.3, glow };
  return pts;
}

// Prénom → points : on dessine le texte (toutes les écritures marchent) et
// on y tire des positions régulières. Largeur 1, centré.
export function writeName(sparks, name, narrow) {
  // Lignes courtes sur un téléphone : les lettres restent grandes.
  const words = name.match(/[^\s-]+-?|-/g) || [name], goal = Math.max(10, Math.ceil(name.length / (narrow ? 4 : 2))); let lines = [''];
  for (const w of words) { const l = lines[lines.length - 1], j = l && !l.endsWith('-') ? `${l} ${w}` : l + w; if (l && j.length > goal) lines.push(w); else lines[lines.length - 1] = j; }
  const S = 150, cv = document.createElement('canvas'), x = cv.getContext('2d', { willReadFrequently: true }), font = `${S}px "Young Serif", Georgia, serif`;
  x.font = font; const w = Math.max(...lines.map((l) => x.measureText(l).width), S) + 20, h = lines.length * S * 1.08 + S * 0.35;
  const f = Math.min(1, 1600 / w); cv.width = Math.ceil(w * f); cv.height = Math.ceil(h * f);
  x.scale(f, f); x.font = font; x.textAlign = 'center'; x.fillStyle = '#fff'; lines.forEach((l, i) => x.fillText(l, w / 2, S * (0.95 + i * 1.08)));
  const d = x.getImageData(0, 0, cv.width, cv.height).data, on = [];
  for (let j = 0; j < cv.height; j++) for (let i = 0; i < cv.width; i++) if (d[(j * cv.width + i) * 4 + 3] > 120) on.push(i, j);
  const { count, uniforms } = sparks.userData, t = sparks.geometry.attributes.target, n = on.length / 2;
  if (!n) return;
  // Grille au pas voulu, puis on complète au hasard : dense et régulier.
  const step = Math.max(1, Math.sqrt(n / count)), cells = new Map(), pick = [];
  for (let i = 0; i < n; i++) { const a = on[i * 2], b = on[i * 2 + 1], key = Math.floor(a / step) + Math.floor(b / step) * 9000; if (!cells.has(key)) { cells.set(key, 1); pick.push(a, b); } }
  const m = pick.length / 2, order = Array.from({ length: m }, (_, i) => i).sort(() => Math.random() - 0.5);
  for (let i = 0; i < count; i++) { let a, b; if (i < m) { a = pick[order[i] * 2]; b = pick[order[i] * 2 + 1]; } else { const r = Math.floor(Math.random() * n); a = on[r * 2]; b = on[r * 2 + 1]; }
    t.setXYZ(i, (a + rand(-0.3, 0.3) * step) / cv.width - 0.5, (0.5 * cv.height - b) / cv.width, rand(-0.008, 0.008)); }
  t.needsUpdate = true; sparks.userData.ratio = cv.height / cv.width; uniforms.grain.value = Math.min(0.012, (Math.max(1, Math.sqrt(n / count)) / cv.width) * 1.05);
}

// Feu d'artifice : gerbes réutilisées, trajectoire calculée sur la carte.
export function makeFireworks(P, slots = 12, per = 130, trail = 5) {
  const n = slots * per * trail, dir = new Float32Array(n * 3), id = new Float32Array(n * 3);
  let i = 0;
  for (let s = 0; s < slots; s++) for (let p = 0; p < per; p++) {
    const y = 1 - 2 * (p + 0.5) / per, a = p * 2.39996, r = Math.sqrt(1 - y * y), v = s % 3 === 1 ? 1 : rand(0.72, 1.05), star = Math.random();
    for (let k = 0; k < trail; k++, i++) { dir.set([Math.cos(a) * r * v, y * v, Math.sin(a) * r * v], i * 3); id.set([s, k / trail, star], i * 3); }
  }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(dir, 3)); g.setAttribute('id', new THREE.BufferAttribute(id, 3));
  const shot = Array.from({ length: slots }, () => new THREE.Vector4(0, 0, 0, -99)), tint = Array.from({ length: slots }, () => new THREE.Vector4(1, 1, 1, 5));
  const uniforms = { uTime: time, shot: { value: shot }, tint: { value: tint }, dpr: { value: 1 }, vh: { value: 800 } };
  const pts = new THREE.Points(g, new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, uniforms,
    vertexShader: `attribute vec3 id; uniform float uTime,vh; uniform vec4 shot[${slots}], tint[${slots}]; varying vec3 c;
      void main(){ int i=int(id.x+.5); vec4 s=shot[i]; vec4 q=tint[i]; float lag=id.y*.26; float t=uTime-s.w-lag; vec3 p; float a;
        if(t<0.){ // La fusée monte : tous les points dans son sillage.
          float u=clamp(1.+(uTime-s.w-id.y*.5-id.z*.25)/1.1,0.,1.); p=vec3(s.x+sin(u*9.)*.05,mix(-1.,s.y,1.-pow(1.-u,2.)),s.z); a=step(.001,u)*step(uTime,s.w+.05)*.05*(1.-id.y); }
        else { float e=(1.-exp(-1.9*t))/1.9; p=s.xyz+position*q.w*e; p.y-=.55*t*t; float life=1.9+id.z*.8; a=pow(max(0.,1.-t/life),1.4)*(1.-id.y*.85);
          a*=mix(1.,.35+.65*step(.4,fract(sin(floor(uTime*18.)+id.z*91.)*43.)),smoothstep(.9,1.6,t)); }
        c=mix(q.rgb,vec3(1.),.55*exp(-max(t,0.)*5.)+.15*step(.85,id.z))*a*1.9; vec4 v=viewMatrix*vec4(p,1.); gl_Position=projectionMatrix*v;
        gl_PointSize=a<.004?0.:max(1.5,.16*(1.-id.y*.6)*projectionMatrix[1][1]*vh*.5/max(.6,-v.z)); }`,
    fragmentShader: `varying vec3 c; void main(){ float r=length(gl_PointCoord-.5)*2.; gl_FragColor=vec4(c*(smoothstep(.5,.0,r)+pow(max(0.,1.-r),2.)*.6),1.);${OUT}}`,
  }));
  pts.frustumCulled = false; pts.renderOrder = 6; pts.visible = false;
  let next = 0; const party = P.party.map(color);
  pts.userData = { uniforms, launch(x, y, z, power, hue) { const s = next++ % slots, c = hue || party[next % party.length]; shot[s].set(x, y, z, time.value + 1.05); tint[s].set(c.r, c.g, c.b, power); return { slot: s, at: time.value + 1.05, color: c }; },
    clear() { shot.forEach((s) => { s.w = -99; }); } };
  return pts;
}

export function makeConfetti(P, count) {
  const g = new THREE.InstancedBufferGeometry().copy(new THREE.PlaneGeometry(0.11, 0.17)), seed = new Float32Array(count * 4), tint = new Float32Array(count * 3), party = P.party.map(color);
  for (let i = 0; i < count; i++) { seed.set([Math.random(), Math.random(), Math.random(), Math.random()], i * 4); party[i % party.length].toArray(tint, i * 3); }
  g.setAttribute('seed', new THREE.InstancedBufferAttribute(seed, 4)); g.setAttribute('tint', new THREE.InstancedBufferAttribute(tint, 3)); g.instanceCount = count;
  const uniforms = { uTime: time, start: { value: -99 } };
  const m = new THREE.Mesh(g, new THREE.ShaderMaterial({ side: THREE.DoubleSide, uniforms,
    vertexShader: `attribute vec4 seed; attribute vec3 tint; uniform float uTime,start; varying vec3 c; varying float l;
      void main(){ float t=uTime-start-seed.x*.35; float up=(1.-exp(-2.6*t)); vec3 p=vec3((seed.y-.5)*9.,.8+4.8*(.45+.55*seed.z),(seed.w-.5)*5.+1.2)*vec3(up,up,up); p.y+=1.2-t*(.55+.35*seed.w); p.x+=sin(t*1.7+seed.z*9.)*.35;
        float a=t*(3.+4.*seed.y)+seed.x*6., b=t*(2.+3.*seed.w); vec3 q=position; q.yz=mat2(cos(a),-sin(a),sin(a),cos(a))*q.yz; q.xy=mat2(cos(b),-sin(b),sin(b),cos(b))*q.xy;
        l=.55+.45*abs(cos(a)); c=tint; gl_Position=projectionMatrix*viewMatrix*vec4(p+q*step(0.,t)*step(0.,p.y),1.); }`,
    fragmentShader: `varying vec3 c; varying float l; void main(){ gl_FragColor=vec4(c*l*.9,1.);${OUT}}` }));
  m.frustumCulled = false; m.visible = false; m.userData = { uniforms };
  return m;
}
