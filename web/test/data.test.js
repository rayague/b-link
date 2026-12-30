import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
import { read, verses, dress, pieces, emojis, parseAvatar, FACES } from '../surprise/data.js'; import { EMOJI } from '../surprise/emoji.js'; import { EMOJI_RE, codeOf } from '../surprise/emoji-code.js';
const link = (o) => '#' + Buffer.from(JSON.stringify(o)).toString('base64url');
const squash = (s) => s.replace(/\s+/g, '');

test('le contenu du lien est relu, émojis compris', () => {
  const g = read(link({ t: ' Léa ', m: 'Bisous 🎂', f: 'Ray', k: 'friends', l: 'en', a: 'curly-m.5.0' }));
  assert.deepEqual([g.to, g.message, g.from, g.mood, g.lang, g.avatar.src], ['Léa', 'Bisous 🎂', 'Ray', 'friends', 'en', '/avatars/curly-m.5.webp']);
});
test('un lien coupé ou trafiqué est refusé ou borné', () => {
  for (const bad of ['', '#', '#abc', '#%%%', link({ t: 'x' }), link({ m: 'x' }), link([]), link({ t: 3, m: {} })]) assert.equal(read(bad), null);
  const g = read(link({ t: 'a'.repeat(500), m: 'b'.repeat(5000), k: 'zzz', a: '../../x.1.1' }));
  assert.deepEqual([g.to.length, g.message.length, g.mood, g.avatar], [60, 900, 'classic', null]);
});
test('seuls les avatars connus sont chargés', () => {
  for (const f of FACES) assert.ok(fs.existsSync(new URL(`../../hosting${parseAvatar(`${f}.3.1`).src}`, import.meta.url)));
  for (const bad of [null, 'woman', 'woman.6.0', 'nobody.1.1', 'https://x.y']) assert.equal(parseAvatar(bad), null);
});
test('le message est découpé sans rien perdre', () => {
  const samples = ['Bises', 'Joyeux anniversaire ! 🎂🎉 Tu es formidable. Que cette année soit douce… et belle ❤️\n\nÀ très vite !', 'mot '.repeat(220).trim(), 'x'.repeat(900),
    'Une phrase vraiment longue, avec des virgules, '.repeat(12).trim(), '🎂'.repeat(200), 'Version 2.0 du bonheur, 3.5 fois plus. "Oui." (Non.)'];
  for (const s of samples) { const v = verses(s); assert.equal(squash(v.join(' ')), squash(s)); assert.ok(v.every((x) => [...x].length <= 260), s.slice(0, 20)); assert.ok(v.length <= 14); }
  assert.equal(verses('Un. Deux. Trois.').length, 1);
});
test('chaque émoji des messages de l’app existe en 3D sur le site', () => {
  for (const c of EMOJI) assert.ok(fs.existsSync(new URL(`../../hosting/emoji/${c}.webp`, import.meta.url)), c);
  for (const l of ['fr', 'en']) for (const line of fs.readFileSync(new URL(`../../assets/messages_${l}.txt`, import.meta.url), 'utf8').split(/\r?\n/)) {
    if (!line || line.startsWith('#')) continue;
    const found = line.match(EMOJI_RE); assert.ok(found, line); for (const e of found) assert.ok(EMOJI.has(codeOf(e)), `${e} : lancer node tools/emoji.mjs`);
  }
});
test('chaque phrase garde son émoji', () => {
  const v = verses("Joyeux anniversaire Léa ! Ferme les yeux une seconde : tu entends ? C'est la vie qui t'applaudit. 👏 Tu es la chanson que je remets. 🎧 Merci pour ton rire, il me répare à chaque fois. 😂");
  assert.equal(v.length, 3); assert.ok(v.every((x) => dress(x).emojis.length === 1), v.join(' | '));
});
test('les émojis sont montrés à part, sans rien perdre du texte', () => {
  assert.deepEqual(dress('Je t’aime ❤️‍🔥 fort ! 👋🏽👋'), { words: 'Je t’aime fort\u00a0!', emojis: [{ e: '❤️‍🔥', src: '/emoji/2764-1f525.webp' }, { e: '👋', src: '/emoji/1f44b.webp' }] });
  assert.equal(dress('Drapeau 🇧🇯 !').words, 'Drapeau 🇧🇯\u00a0!'); assert.equal(dress('💖💌🎂🎉🎈').emojis.length, 3); assert.deepEqual(emojis('12 #1 ©'), []);
  const s = 'A 🎂 b\n❤️ c 🇧🇯'; assert.equal(pieces(s).map((x) => x.e || x).join(''), s); assert.equal(pieces(s).filter((x) => x.src).length, 2);
});
