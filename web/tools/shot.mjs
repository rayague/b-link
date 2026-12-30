// Captures de la page surprise dans un vrai Chrome, avec les en-têtes de
// firebase.json : node tools/shot.mjs <dossier> <WxH@dpr> <mood> <étapes>
// étapes : gift, open, v0, v1…, sky, cake, party, letter, still, nogl, broken, card (image du cadeau seul, pour l'app)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import puppeteer from 'puppeteer-core'; import { execFileSync } from 'node:child_process';
const [dir, size = '390x844@2', mood = 'classic', steps = 'gift', extra = '{}'] = process.argv.slice(2), [, w, h, dpr] = /(\d+)x(\d+)@([\d.]+)/.exec(size), root = path.resolve(import.meta.dirname, '../../hosting');
fs.mkdirSync(dir, { recursive: true }); const js = path.join(dir, 's.dev.js'); execFileSync(process.execPath, [path.join(import.meta.dirname, '../build.mjs'), '--dev', js]);
const headers = JSON.parse(fs.readFileSync(path.join(root, '../firebase.json'))).hosting.headers.find((x) => x.source === '/s').headers;
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.png': 'image/png', '.woff2': 'font/woff2' };
const server = http.createServer((q, r) => { const p = q.url.split('?')[0], f = p === '/s' ? path.join(root, 's.html') : p === '/s.js' ? js : path.join(root, p); if (p === '/s') headers.forEach((x) => r.setHeader(x.key, x.value)); if (!fs.existsSync(f)) { r.statusCode = 404; return r.end(); } r.setHeader('content-type', types[path.extname(f)] || 'text/plain'); r.end(fs.readFileSync(f)); }).listen(0);
const data = { t: 'Camille', m: "Joyeux anniversaire Camille ! 🎂 Tu fais partie de ces personnes qui rendent le monde plus doux rien qu'en y passant. Merci pour ton rire, pour ta patience, et pour toutes ces fois où tu as été là sans qu'on te le demande. Que cette année t'apporte autant de lumière que tu en donnes ✨ Je t'embrasse très fort.", f: 'Ray', k: mood, l: 'fr', a: 'curly-m.5.0', ...JSON.parse(extra) };
const list = steps.split(','), nogl = list.includes('nogl'), wait = (ms) => new Promise((r) => setTimeout(r, ms));
const b = await puppeteer.launch({ executablePath: process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: true, args: nogl ? ['--disable-gpu', '--disable-3d-apis'] : ['--use-angle=d3d11', '--ignore-gpu-blocklist', '--enable-gpu'] });
try {
  const p = await b.newPage(); p.on('console', (m) => console.log(m.type(), m.text().slice(0, 900))); p.on('pageerror', (e) => console.log('ERR', e.message)); p.on('requestfailed', (q) => console.log('ÉCHEC', q.url()));
  if (list.includes('still')) await p.emulateMediaFeatures([{ name: 'prefers-reduced-motion', value: 'reduce' }]);
  await p.setViewport({ width: +w, height: +h, deviceScaleFactor: +dpr, isMobile: +w < 800, hasTouch: +w < 800 });
  const t0 = Date.now(); await p.goto(`http://127.0.0.1:${server.address().port}/s#${list.includes('broken') ? 'xx' : Buffer.from(JSON.stringify(data)).toString('base64url')}`);
  await p.waitForSelector('.ready', { timeout: 60000 }); console.log('prêt en', Date.now() - t0, 'ms'); await wait(1900);
  const snap = async (n) => { await p.screenshot({ path: path.join(dir, `${n}.png`) }); }, scroll = async (at) => { await p.evaluate((a) => { const s = document.getElementById('story'); scrollTo(0, (s.offsetHeight - innerHeight) * (a / window.__s.total)); }, at); await wait(2100); };
  for (const s of list) {
    if (['gift', 'still', 'nogl', 'broken'].includes(s)) { await snap(s); if (s === 'still' || s === 'nogl') await p.screenshot({ path: path.join(dir, `${s}-tout.png`), fullPage: true }); continue; }
    if (s === 'card') { await p.evaluate(() => { document.querySelector('main').style.display = 'none'; }); await wait(400); await snap('card'); continue; }
    const st = await p.evaluate(() => window.__s.state().stage);
    if (st === 'gift') { await p.click('#open'); if (s === 'open') { await wait(1500); await snap('open'); continue; } await p.waitForFunction(() => window.__s.state().stage === 'story', { timeout: 40000 }); await wait(300); }
    else if (st === 'opening') { await p.waitForFunction(() => window.__s.state().stage === 'story', { timeout: 40000 }); }
    const total = await p.evaluate(() => window.__s.total);
    if (/^v\d/.test(s)) await scroll(+s.slice(1) * 1.25 + 0.5); else if (s === 'sky') await scroll(total - 1.35 - 1.05); else if (s === 'cake') await scroll(total);
    else if (s === 'party') { await scroll(total); await p.evaluate(() => { for (let i = 0; i < 5; i++) window.__s.out(i, 0.3); }); await wait(6200); }
    else if (s === 'letter') { await p.waitForFunction(() => !document.documentElement.classList.contains('locked'), { timeout: 30000 }); await p.evaluate(() => document.getElementById('letter').scrollIntoView()); await wait(900); }
    await snap(s);
  }
  if (await p.evaluate(() => !!window.__s)) console.log(JSON.stringify(await p.evaluate(async () => { const w = window.__s.world; let n = 0; const t = performance.now(); await new Promise((r) => { const f = () => { if (++n === 40) r(); else requestAnimationFrame(f); }; requestAnimationFrame(f); }); return { ms: Math.round((performance.now() - t) / 40), appels: w.info.render.calls, triangles: w.info.render.triangles, qualité: w.quality }; })));
} finally { await b.close(); server.close(); }
