// Le globe de « Même jour » : node tools/globe.mjs <dossier three-globe>
// (npm pack three-globe, puis décompresser). Produit assets/globe, à partir
// des images de la NASA (Blue Marble, Black Marble : domaine public), et
// lib/widgets/globe/country_points.dart depuis Natural Earth.
import fs from 'node:fs'; import path from 'node:path'; import sharp from 'sharp'; import { createRequire } from 'node:module'; import { feature } from 'topojson-client'; import { geoArea, geoCentroid } from 'd3-geo';
const here = import.meta.dirname, root = path.join(here, '../..'), out = path.join(root, 'assets/globe'); fs.mkdirSync(out, { recursive: true });

// ---------- Centre de chaque pays (sa plus grande terre) ----------
const atlas = createRequire(import.meta.url)('world-atlas/countries-50m.json'), world = feature(atlas, atlas.objects.countries).features;
const en = new Intl.DisplayNames(['en'], { type: 'region' }), norm = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/&/g, 'and').replace(/\bst\b\.?/g, 'saint').replace(/[^a-z]/g, '');
const alias = { CD: 'Dem. Rep. Congo', CG: 'Congo', CI: "Côte d'Ivoire", US: 'United States of America', BA: 'Bosnia and Herz.', CF: 'Central African Rep.', DO: 'Dominican Rep.', GQ: 'Eq. Guinea', SZ: 'eSwatini', MK: 'Macedonia', MM: 'Myanmar', PS: 'Palestine', SS: 'S. Sudan', EH: 'W. Sahara', CZ: 'Czechia', TR: 'Turkey', FK: 'Falkland Is.', SB: 'Solomon Is.', HK: 'Hong Kong', MO: 'Macao', CV: 'Cabo Verde', ST: 'São Tomé and Principe', AG: 'Antigua and Barb.', KN: 'St. Kitts and Nevis', VC: 'St. Vin. and Gren.', PF: 'Fr. Polynesia', MH: 'Marshall Is.', KY: 'Cayman Is.', FO: 'Faeroe Is.', CK: 'Cook Is.', VG: 'British Virgin Is.', VI: 'U.S. Virgin Is.', TC: 'Turks and Caicos Is.', MP: 'N. Mariana Is.', PM: 'St. Pierre and Miquelon', WF: 'Wallis and Futuna Is.', PN: 'Pitcairn Is.', AX: 'Åland', BL: 'St-Barthélemy', MF: 'St-Martin', SX: 'Sint Maarten', VA: 'Vatican' };
// Absents de la carte (trop petits, ou rattachés à la métropole).
const extra = { AC: [-7.9, -14.4], GP: [16.2, -61.6], MQ: [14.6, -61], GF: [4, -53], RE: [-21.1, 55.5], YT: [-12.8, 45.2], GI: [36.1, -5.4], TV: [-8.5, 179.2], TK: [-9.2, -171.8], SJ: [78, 16], BQ: [12.2, -68.3], CX: [-10.5, 105.7], CC: [-12.2, 96.9], NF: [-29, 168], UM: [19.3, 166.6], BV: [-54.4, 3.4], IO: [-7.3, 72.4], TF: [-49.3, 69.5], GS: [-54.4, -36.6], HM: [-53.1, 73.5], XK: [42.6, 20.9] };
const by = new Map(world.map((f) => [norm(f.properties.name), f])), pts = {}, missing = [];
for (let a = 65; a < 91; a++) for (let b = 65; b < 91; b++) {
  const c = String.fromCharCode(a, b); let n; try { n = en.of(c); } catch { continue; } if (!n || n === c || /unknown|european union|zone|pseudo|outlying oceania/i.test(n)) continue;
  if (extra[c]) { pts[c] = extra[c]; continue; }
  const f = by.get(norm(alias[c] || n)); if (!f) { missing.push(`${c} ${n}`); continue; }
  const parts = f.geometry.type === 'MultiPolygon' ? f.geometry.coordinates.map((x) => ({ type: 'Polygon', coordinates: x })) : [f.geometry];
  const [lon, lat] = geoCentroid(parts.reduce((x, y) => (geoArea(y) > geoArea(x) ? y : x))); pts[c] = [+lat.toFixed(1), +lon.toFixed(1)];
}
console.log(Object.keys(pts).length, 'pays ; sans position :', missing.join(', ') || 'aucun');
fs.mkdirSync(path.join(root, 'lib/widgets/globe'), { recursive: true });
fs.writeFileSync(path.join(root, 'lib/widgets/globe/country_points.dart'), `// Généré par web/tools/globe.mjs (Natural Earth, domaine public).\n// Centre de chaque pays : latitude, longitude.\nconst countryPoints = <String, (double, double)>{\n${Object.entries(pts).map(([c, [a, b]]) => `  '${c}': (${a}, ${b}),`).join('\n')}\n};\n`);

// ---------- La Terre de jour ----------
const src = path.join(process.argv[2] || '', 'example/img'), W = 2048, H = 1024;
if (!process.argv[2]) process.exit();
await sharp(path.join(src, 'earth-blue-marble.jpg')).resize(W, H, { kernel: 'lanczos3' }).webp({ quality: 82, effort: 6, smartSubsample: true }).toFile(path.join(out, 'day.webp'));

// ---------- Lumières des villes (en haut) et nuages (en bas), en gris ----------
const NW = 1536, NH = 768;
const night = await sharp(path.join(src, 'earth-night.jpg')).removeAlpha().raw().toBuffer({ resolveWithObject: true }), warm = Buffer.alloc(night.info.width * night.info.height);
for (let i = 0; i < warm.length; i++) warm[i] = Math.max(0, Math.min(255, (night.data[i * 3] - 0.5 * night.data[i * 3 + 2] - 4) * 3));
const gray = { raw: { width: night.info.width, height: night.info.height, channels: 1 } }, grayOf = (s) => s.extractChannel(0).raw().toBuffer();
const sharpLights = await grayOf(sharp(warm, gray).resize(NW, NH)), glow = await grayOf(sharp(await grayOf(sharp(warm, gray).resize(NW, NH)), { raw: { width: NW, height: NH, channels: 1 } }).blur(2.2)), data = Buffer.alloc(NW * NH * 2);
for (let i = 0; i < NW * NH; i++) data[i] = Math.min(255, sharpLights[i] * 1.5 + glow[i] * 1.6);
// Nuages : bruit en 3D sur la sphère (sans couture), tordu par les vents.
const perm = new Uint8Array(512); { let s = 7; const p = [...Array(256).keys()]; for (let i = 255; i > 0; i--) { s = (s * 16807) % 2147483647; const j = s % (i + 1); [p[i], p[j]] = [p[j], p[i]]; } for (let i = 0; i < 512; i++) perm[i] = p[i & 255]; }
const fade = (t) => t * t * t * (t * (t * 6 - 15) + 10), mix = (a, b, t) => a + (b - a) * t, grad = (h, x, y, z) => { const u = (h & 15) < 8 ? x : y, v = (h & 15) < 4 ? y : (h & 13) === 12 ? x : z; return (h & 1 ? -u : u) + (h & 2 ? -v : v); };
function noise(x, y, z) { const X = Math.floor(x), Y = Math.floor(y), Z = Math.floor(z); x -= X; y -= Y; z -= Z; const u = fade(x), v = fade(y), w = fade(z), A = perm[X & 255] + (Y & 255), AA = perm[A & 511] + (Z & 255), AB = perm[(A + 1) & 511] + (Z & 255), B = perm[(X + 1) & 255] + (Y & 255), BA = perm[B & 511] + (Z & 255), BB = perm[(B + 1) & 511] + (Z & 255), g = (i, a, b, c) => grad(perm[i & 511], a, b, c);
  return mix(mix(mix(g(AA, x, y, z), g(BA, x - 1, y, z), u), mix(g(AB, x, y - 1, z), g(BB, x - 1, y - 1, z), u), v), mix(mix(g(AA + 1, x, y, z - 1), g(BA + 1, x - 1, y, z - 1), u), mix(g(AB + 1, x, y - 1, z - 1), g(BB + 1, x - 1, y - 1, z - 1), u), v), w); }
const fbm = (x, y, z, o) => { let s = 0, a = 0.5; for (let i = 0; i < o; i++) { s += a * noise(x, y, z); x = x * 2.03 + 11.3; y = y * 2.03 + 5.1; z = z * 2.03 + 7.7; a *= 0.53; } return s; };
const step = (a, b, x) => { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
for (let j = 0; j < NH; j++) { const la = (0.5 - (j + 0.5) / NH) * Math.PI, y = Math.sin(la), r = Math.cos(la);
  // Ciel plus chargé à l'équateur et dans les tempêtes du 50e parallèle.
  const belt = 0.10 * Math.exp(-((la / 0.16) ** 2)) + 0.13 * Math.exp(-(((Math.abs(la) - 0.92) / 0.25) ** 2)) - 0.12 * Math.exp(-(((Math.abs(la) - 0.42) / 0.17) ** 2));
  for (let i = 0; i < NW; i++) { const lo = (i / NW) * Math.PI * 2 + 0.16 * Math.sin(la * 3), x = r * Math.cos(lo), z = r * Math.sin(lo), q = fbm(x * 2.2, y * 3.4, z * 2.2, 4), k = fbm(x * 2.2 + 9 + q, y * 3.4 - q, z * 2.2 + 4, 4);
    const n = fbm(x * 3 + 2.6 * q, y * 5 + 2.6 * k, z * 3 + 1.6 * q, 7); data[NW * NH + j * NW + i] = 235 * step(0.05, 0.5, n + belt) ** 1.15; } }
await sharp(data, { raw: { width: NW, height: NH * 2, channels: 1 } }).webp({ quality: 76, effort: 6 }).toFile(path.join(out, 'night_clouds.webp'));
for (const f of fs.readdirSync(out)) console.log(f, Math.round(fs.statSync(path.join(out, f)).size / 1024), 'Ko');
