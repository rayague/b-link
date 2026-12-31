// Récupère les émojis 3D « Fluent Emoji » de Microsoft (licence MIT) utilisés
// par les messages de l'app, et quelques autres très courants :
// node tools/emoji.mjs   → hosting/emoji/*.webp et surprise/emoji.js
import fs from 'node:fs'; import sharp from 'sharp'; import { codeOf, EMOJI_RE } from '../surprise/emoji-code.js';
const REPO = 'microsoft/fluentui-emoji', root = new URL('../../', import.meta.url), out = new URL('hosting/emoji/', root);
const COMMON = '🥰😍😘😊😁😂🤣😅😎🤩🥳🤗😇😋😜😉🥺😭😢🙏👏🙌💪👍👋🤝🫶🤞✌️👌❤️🧡💛💚💙💜🖤🤍🤎💖💗💓💞💕💘💝💟❣️❤️‍🔥✨⭐🌟💫🌠🔥💯🎉🎊🎈🎁🎀🎂🍰🧁🥂🍾🍻🍷🎶🎵🎤🎧💃🕺🌹🌸🌺🌻🌷💐🌼🍀🌿🌴🌈☀️🌞🌙🌊🌍👑💎🏆🥇⚽🏀🚀✈️🏖️📸🎬📖☕🍕🍫🍦🍿🐶🐱🦋🕊️🦁🐻🐰👶👼😺💌💋🎆🎇🪄🎮🏡🙈😴🤔🤭😏😱🤯💥🍹🥤';
const texts = ['fr', 'en'].map((l) => fs.readFileSync(new URL(`assets/messages_${l}.txt`, root), 'utf8').replace(/^#.*$/gm, '')).join(' ') + COMMON;
const want = new Set((texts.match(EMOJI_RE) || []).map(codeOf));
const get = async (path) => { for (let i = 0; ; i++) { const r = await fetch(`https://raw.githubusercontent.com/${REPO}/main/${path.split('/').map(encodeURIComponent).join('/')}`); if (r.ok) return r; if (i > 2) throw new Error(`${path} ${r.status}`); } };
const tree = (await (await fetch(`https://api.github.com/repos/${REPO}/git/trees/main?recursive=1`)).json()).tree.map((t) => t.path);
const pool = async (jobs, n, f) => { await Promise.all(Array.from({ length: n }, async () => { for (let j; (j = jobs.pop());) await f(j); })); };
const found = new Map();
await pool(tree.filter((p) => /^assets\/[^/]+\/metadata\.json$/.test(p)), 48, async (p) => { const m = await (await get(p)).json(), c = m.unicode.toLowerCase().split(/[ -]/).filter((x) => x !== 'fe0f' && x !== '200d').join('-'); if (want.has(c)) found.set(c, p.replace('/metadata.json', '')); });
fs.mkdirSync(out, { recursive: true }); let size = 0; const done = [];
await pool([...found], 10, async ([code, dir]) => {
  const png = tree.find((p) => p.startsWith(`${dir}/3D/`) && p.endsWith('.png')) || tree.find((p) => p.startsWith(`${dir}/Default/3D/`) && p.endsWith('.png')); if (!png) return;
  const webp = await sharp(Buffer.from(await (await get(png)).arrayBuffer())).webp({ quality: 84, alphaQuality: 90, effort: 5 }).toBuffer();
  fs.writeFileSync(new URL(`${code}.webp`, out), webp); size += webp.length; done.push(code);
});
for (const f of fs.readdirSync(out)) if (f.endsWith('.webp') && !done.includes(f.slice(0, -5))) fs.rmSync(new URL(f, out));
fs.copyFileSync(new URL('hosting/avatars/LICENSE.txt', root), new URL('LICENSE.txt', out));
fs.writeFileSync(new URL('../surprise/emoji.js', import.meta.url), `// Généré par tools/emoji.mjs : émojis disponibles en 3D.\nexport const EMOJI = new Set('${done.sort().join(' ')}'.split(' '));\n`);
console.log(done.length, 'émojis,', Math.round(size / 1024), 'Ko ; sans 3D :', [...want].filter((c) => !done.includes(c)).join(' ') || 'aucun');
