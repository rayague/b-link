// Parcours complet de la page construite, comme une vraie personne :
// ouvrir, défiler, souffler, relire, rejouer. node tools/check.mjs [https://site en ligne]
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import assert from 'node:assert/strict'; import puppeteer from 'puppeteer-core';
const root = path.resolve(import.meta.dirname, '../../hosting'), headers = JSON.parse(fs.readFileSync(path.join(root, '../firebase.json'))).hosting.headers.find((x) => x.source === '/s').headers;
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.png': 'image/png', '.woff2': 'font/woff2' };
const server = http.createServer((q, r) => { const p = q.url.split('?')[0], f = path.join(root, p === '/s' ? 's.html' : p); if (p === '/s') headers.forEach((x) => r.setHeader(x.key, x.value)); if (!fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.statusCode = 404; return r.end(); } r.setHeader('content-type', types[path.extname(f)] || 'text/plain'); r.end(fs.readFileSync(f)); }).listen(0);
const base = process.argv[2] || `http://127.0.0.1:${server.address().port}`, wait = (ms) => new Promise((r) => setTimeout(r, ms));
const url = (o) => `${base}/s#${Buffer.from(JSON.stringify(o)).toString('base64url')}`;
const b = await puppeteer.launch({ executablePath: process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: true, args: ['--use-angle=d3d11', '--ignore-gpu-blocklist', '--enable-gpu', '--autoplay-policy=no-user-gesture-required'] });
const errors = [], outside = [];
try {
  const p = await b.newPage(); p.on('console', (m) => { if (['error', 'warn'].includes(m.type())) errors.push(m.text().slice(0, 300)); }); p.on('pageerror', (e) => errors.push(e.message));
  p.on('request', (q) => { if (!q.url().startsWith(base) && !q.url().startsWith('data:') && !q.url().startsWith('blob:')) outside.push(q.url()); if (q.url().includes('SECRET')) outside.push('contenu envoyé'); });
  const W = 390, H = 844; await p.setViewport({ width: W, height: H, deviceScaleFactor: 1 });
  const evil = '<img src=x onerror=window.pwned=1>';
  await p.goto(url({ t: 'Léa', m: `Un premier mot pour toi, qui compte tant pour nous tous depuis toujours. ${evil} Et puis une dernière phrase, pour que tu souries toute la journée !`, f: evil, k: 'friends', l: 'fr', a: 'scarf.4.2' }));
  const stage = () => p.evaluate(() => document.documentElement.dataset.stage), seen = (id) => p.evaluate((i) => { const e = document.querySelector(i), s = getComputedStyle(e); return s.visibility === 'visible' && +s.opacity > 0.9 && s.display !== 'none'; }, id);
  await p.waitForSelector('.ready', { timeout: 60000 });
  for (let round = 0; round < 2; round++) {
    assert.equal(await stage(), 'gift'); await p.mouse.move(W / 2, 500); await p.mouse.wheel({ deltaY: 2000 }); await wait(1400);
    assert.equal(await p.evaluate(() => scrollY), 0, 'on ne défile pas avant d’ouvrir'); assert.ok(await seen('#from'));
    await p.mouse.click(W / 2, 520); await p.waitForFunction(() => document.documentElement.dataset.stage === 'story', { timeout: 40000 });
    assert.match(await p.evaluate(() => [...document.querySelectorAll('.verse')].filter((v) => getComputedStyle(v).visibility === 'visible').map((v) => v.textContent).join('|')), /^Un premier mot[^|]*$/, 'une seule strophe à la fois');
    for (let i = 0; i < 60; i++) { await p.mouse.wheel({ deltaY: 260 }); await wait(45); } await wait(2200);
    assert.ok(await seen('#cake'), 'le gâteau attend'); assert.equal(await stage(), 'story');
    for (let y = 260; y < 470 && (await stage()) === 'story'; y += 16) { await p.mouse.move(80, y); await p.mouse.down(); await p.mouse.move(310, y, { steps: 26 }); await p.mouse.up(); }
    await p.waitForFunction(() => document.documentElement.dataset.stage === 'party', { timeout: 8000 });
    await p.waitForFunction(() => !document.documentElement.classList.contains('hold'), { timeout: 20000 }); assert.ok(await seen('#headline')); assert.ok(!(await seen('#cake')));
    for (let i = 0; i < 14; i++) { await p.mouse.wheel({ deltaY: 260 }); await wait(45); } await wait(700);
    assert.ok(await p.evaluate(() => document.getElementById('letter').getBoundingClientRect().top < 200), 'la lettre est lisible');
    if (round === 0) { await p.click('#replay'); await wait(1200); }
  }
  await p.click('#sound'); assert.equal(await p.$eval('#sound', (e) => e.getAttribute('aria-pressed')), 'false');
  assert.equal(await p.evaluate(() => window.pwned), undefined); assert.equal(await p.$$eval('main img[src="x"]', (e) => e.length), 0);
  assert.deepEqual(outside, []); assert.deepEqual(errors, []);
  console.log('Parcours complet : OK (deux fois de suite, aucune erreur, aucune requête extérieure)');
} catch (e) { console.log('ÉCHEC', e.message, errors); process.exitCode = 1; } finally { await b.close(); server.close(); }
