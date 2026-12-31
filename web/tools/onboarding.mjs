// Images 3D de la présentation de l'app : node tools/onboarding.mjs [sortie] [cake,gift,lantern,plates,globe]
// Produit assets/onboarding (webp) et les données de lib/widgets/onboarding (points du globe, mèches du gâteau).
import fs from 'node:fs'; import path from 'node:path'; import http from 'node:http'; import esbuild from 'esbuild'; import puppeteer from 'puppeteer-core'; import sharp from 'sharp';
const here = import.meta.dirname, dir = path.resolve(process.argv[2] || path.join(here, '../../assets/onboarding')), only = (process.argv[3] || 'cake,gift,lantern,plates,globe').split(',');
fs.mkdirSync(dir, { recursive: true });
const js = (await esbuild.build({ entryPoints: [path.join(here, 'onboarding.entry.js')], bundle: true, write: false, format: 'iife' })).outputFiles[0].text;
const server = http.createServer((q, r) => { r.setHeader('content-type', q.url === '/x.js' ? 'text/javascript' : 'text/html'); r.end(q.url === '/x.js' ? js : '<!doctype html><script src="/x.js"></script>'); }).listen(0);
if (only.includes('globe')) {
  // Points de terre ferme (Natural Earth, domaine public), répartis également.
  const { createRequire } = await import('node:module'), { feature } = await import('topojson-client'), { geoContains } = await import('d3-geo');
  const w = createRequire(import.meta.url)('world-atlas/land-110m.json'), land = feature(w, w.objects.land), pts = [], N = 4300;
  for (let i = 0; i < N; i++) { const lat = Math.asin(1 - (2 * (i + 0.5)) / N) * 180 / Math.PI, lon = ((i * 137.50776405) % 360) - 180; if (lat > -58 && geoContains(land, [lon, lat])) pts.push(Math.round(lat), Math.round(lon)); }
  fs.writeFileSync(path.join(here, '../../lib/widgets/onboarding/globe_points.dart'), `// Généré par web/tools/onboarding.mjs (Natural Earth, domaine public).\n// Latitude, longitude des points de terre ferme, en degrés.\nconst globePoints = <int>[\n${pts.join(',').replace(/(.{1,74}),/g, '  $1,\n')},\n];\n`); console.log('points', pts.length / 2);
}
if (!only.some((x) => x !== 'globe')) { server.close(); process.exit(); }
const b = await puppeteer.launch({ executablePath: process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: true, protocolTimeout: 240000, args: ['--use-angle=d3d11', '--ignore-gpu-blocklist', '--enable-gpu'] });
const buf = (u) => Buffer.from(u.split(',')[1], 'base64');
// Planche : les images d'un mouvement, côte à côte (une seule texture).
async function sheet(name, frames, size, cols, q) {
  const rows = Math.ceil(frames.length / cols);
  const cells = await Promise.all(frames.map(async (f, i) => ({ input: await sharp(buf(f)).resize(size, size, { kernel: 'lanczos3' }).png().toBuffer(), left: (i % cols) * size, top: Math.floor(i / cols) * size })));
  await sharp({ create: { width: cols * size, height: rows * size, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } } }).composite(cells).webp({ quality: q, alphaQuality: 90, effort: 6, smartSubsample: true }).toFile(path.join(dir, name)); console.log(name, Math.round(fs.statSync(path.join(dir, name)).size / 1024), 'Ko');
}
try {
  const p = await b.newPage(); p.on('console', (m) => console.log(m.text().slice(0, 400))); p.on('pageerror', (e) => console.log('ERR', e.message)); await p.goto(`http://127.0.0.1:${server.address().port}/`);
  if (only.includes('cake')) { const c = await p.evaluate(() => window.cake('classic', 1080, 25, 36, 0.98)); await sheet('cake.webp', c.out, 540, 5, 82); fs.writeFileSync(path.join(here, '../../lib/widgets/onboarding/cake_flames.dart'), `// Généré depuis web/tools/onboarding.mjs : où se trouvent les cinq mèches\n// sur chaque image de cake.webp (x puis y, de 0 à 1).\nconst cakeFlames = <List<double>>[\n${c.tips.map((f) => `  [${f.flat().join(', ')}],`).join('\n')}\n];\n`); }
  if (only.includes('gift')) { const c = await p.evaluate(() => window.gift('romantic', 1080, 25, 0.98)); await sheet('gift.webp', c.out, 540, 5, 82); }
  if (only.includes('lantern')) { const c = await p.evaluate(() => window.lantern('classic', 1024, 0.98)); await sheet('lantern.webp', c.out, 256, 3, 88); }
  if (only.includes('plates')) for (const [n, o] of Object.entries({
    1: { mood: 'classic', pos: [0, 2.6, 9], look: [0, 4.6, -10] },
    2: { mood: 'friends', pos: [0, 5, 9], look: [0, 9.5, -10], shift: 30 },
    3: { mood: 'romantic', pos: [0, 2.6, 9], look: [0, 4.6, -10], shift: -40 },
    4: { mood: 'family', pos: [0, 3.2, 9], look: [0, 6, -10], shift: 70 },
    5: { mood: 'classic', pos: [0, 5, 9], look: [0, 9, -10], shift: -20, lanterns: 110, time: 9 },
  })) { const c = await p.evaluate((x) => window.plate(x), { w: 1400, h: 2000, ...o }); await sharp(buf(c.out[0])).resize(1100, 1571).webp({ quality: 90, effort: 6, smartSubsample: true }).toFile(path.join(dir, `sky${n}.webp`)); console.log(`sky${n}`, Math.round(fs.statSync(path.join(dir, `sky${n}.webp`)).size / 1024), 'Ko'); }
} finally { await b.close(); server.close(); }
