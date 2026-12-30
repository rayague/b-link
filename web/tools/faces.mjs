// Récupère les visages 3D « Fluent Emoji » de Microsoft (licence MIT) et les
// allège pour l'app et le site : node tools/faces.mjs
// Un avatar = un visage + une carnation (1 clair … 5 foncé), ex. « curly-w.4 ».
import fs from 'node:fs'; import sharp from 'sharp';
export const FACES = {
  'woman': 'Woman', 'man': 'Man', 'person': 'Person', 'curly-w': 'Woman curly hair', 'curly-m': 'Man curly hair', 'scarf': 'Woman with headscarf',
  'beard': 'Man beard', 'bald-m': 'Man bald', 'bald-w': 'Woman bald', 'turban': 'Man wearing turban', 'turban-w': 'Woman wearing turban', 'blond-w': 'Woman blonde hair', 'blond-m': 'Man blonde hair',
  'red-w': 'Woman red hair', 'red-m': 'Man red hair', 'white-w': 'Woman white hair', 'white-m': 'Man white hair', 'old-w': 'Old woman', 'old-m': 'Old man', 'girl': 'Girl', 'boy': 'Boy',
  'student-w': 'Woman student', 'student-m': 'Man student', 'singer-w': 'Woman singer', 'singer-m': 'Man singer', 'artist-w': 'Woman artist', 'artist-m': 'Man artist', 'cook-w': 'Woman cook', 'cook-m': 'Man cook',
  'astro-w': 'Woman astronaut', 'astro-m': 'Man astronaut', 'hero-w': 'Woman superhero', 'hero-m': 'Man superhero',
};
const TONES = ['Light', 'Medium-Light', 'Medium', 'Medium-Dark', 'Dark'], REPO = 'microsoft/fluentui-emoji';
const root = new URL('../../', import.meta.url), app = new URL('assets/avatars/', root), site = new URL('hosting/avatars/', root);
fs.mkdirSync(app, { recursive: true }); fs.mkdirSync(site, { recursive: true });
const tree = (await (await fetch(`https://api.github.com/repos/${REPO}/git/trees/main?recursive=1`)).json()).tree.map((t) => t.path);
const jobs = Object.entries(FACES).flatMap(([id, name]) => TONES.map((tone, i) => ({ out: `${id}.${i + 1}.webp`, path: tree.find((p) => p.startsWith(`assets/${name}/${tone}/3D/`) && p.endsWith('.png')) })));
let size = 0; const missing = [];
await Promise.all(Array.from({ length: 10 }, async () => {
  for (let j; (j = jobs.pop());) {
    if (!j.path) { missing.push(j.out); continue; }
    const r = await fetch(`https://raw.githubusercontent.com/${REPO}/main/${j.path.split('/').map(encodeURIComponent).join('/')}`); if (!r.ok) throw new Error(j.path + ' ' + r.status);
    const webp = await sharp(Buffer.from(await r.arrayBuffer())).webp({ quality: 86, alphaQuality: 90, effort: 5 }).toBuffer();
    size += webp.length; fs.writeFileSync(new URL(j.out, app), webp); fs.writeFileSync(new URL(j.out, site), webp);
  }
}));
console.log('manquants :', missing.join(' ') || 'aucun', '| total', Math.round(size / 1024), 'Ko');
