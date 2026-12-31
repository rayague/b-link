import { EMOJI } from './emoji.js';
import { EMOJI_RE, codeOf } from './emoji-code.js';

// Contenu de la surprise. Tout est dans le lien, après « # » : cette partie
// n'est jamais transmise au serveur. Lu comme du texte simple et borné : un
// lien trafiqué ne peut ni injecter de code ni afficher une page entière.
// Limites et champs partagés avec lib/utils/surprise_link.dart.
const clean = (v, max) => (typeof v === 'string' ? v.trim().slice(0, max) : '');

export const FACES = ['woman', 'man', 'person', 'curly-w', 'curly-m', 'scarf', 'beard', 'girl', 'boy', 'old-w', 'old-m', 'turban-w', 'turban', 'bald-w', 'bald-m',
  'blond-w', 'blond-m', 'red-w', 'red-m', 'white-w', 'white-m', 'student-w', 'student-m', 'singer-w', 'singer-m', 'artist-w', 'artist-m',
  'cook-w', 'cook-m', 'astro-w', 'astro-m', 'hero-w', 'hero-m'];
const BUSTS = /^(scarf|student|singer|artist|cook|astro|hero)/;
// Fonds : mêmes valeurs que lib/utils/avatar.dart.
export const BACKDROPS = [['#ffd8a8', '#ff9f7a'], ['#c9d6ff', '#8ea2f0'], ['#ffd3e0', '#f191b0'], ['#c8f0dc', '#73cba4'],
  ['#ffe9a8', '#f3bd4e'], ['#e2d4ff', '#a78bea'], ['#ffd0c2', '#f0846a'], ['#cdeefa', '#74bfe0']];

export function parseAvatar(code) {
  const m = /^([a-z]+(?:-[wm])?)\.([1-5])\.([0-7])$/.exec(typeof code === 'string' ? code : '');
  return m && FACES.includes(m[1]) ? { src: `/avatars/${m[1]}.${m[2]}.webp`, colors: BACKDROPS[+m[3]], bust: BUSTS.test(m[1]) } : null;
}

export function read(hash) {
  try {
    const bytes = Uint8Array.from(atob(hash.replace(/^#/, '').replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
    const d = JSON.parse(new TextDecoder().decode(bytes));
    const to = clean(d.t, 60), message = clean(d.m, 900);
    if (!to || !message) return null;
    return {
      to, message, from: clean(d.f, 60), avatar: parseAvatar(d.a),
      mood: ['romantic', 'family', 'friends'].includes(d.k) ? d.k : 'classic',
      lang: d.l === 'en' ? 'en' : 'fr',
    };
  } catch (_) { return null; }
}

// Découpe le message en strophes : une phrase ou deux par écran, sans rien
// perdre. Une phrase très longue est coupée à une virgule.
export function verses(text) {
  const target = Math.max(95, text.length / 7);
  const parts = text.split(/\n+/).flatMap((line) => line.match(/.+?(?:[.!?…]+[^\p{L}\p{N}"«([]*(?=\s|$|\p{L})|$)/gsu) || [])
    .flatMap((s) => (s.length > 190 ? s.match(/.{60,170}?(?:[,;:]\s|\s(?=\S{0,20}$))|.{1,170}(?:\s|$)|.{1,170}/gsu) : [s]))
    .map((s) => s.trim()).filter(Boolean);
  const out = [];
  for (const s of parts) {
    const last = out[out.length - 1];
    // Une phrase attend son émoji ; une fois qu'elle l'a, elle est complète.
    const done = last && last.length > 26 && emojis(last).length, room = emojis(s).length && !emojis(last || '').length ? 165 : target;
    if (last && !done && last.length + s.length < room) out[out.length - 1] = `${last} ${s}`;
    else out.push(s);
  }
  return out;
}

// Émojis d'un texte, en images 3D : [{ e, src }]. Un émoji sans version 3D
// reste dans le texte, dessiné par le téléphone.
export const emojis = (text) => (text.match(EMOJI_RE) || []).map((e) => ({ e, code: codeOf(e) })).filter((x) => EMOJI.has(x.code)).map((x) => ({ e: x.e, src: `/emoji/${x.code}.webp` }));

// Une strophe : ses mots, et ses émojis (trois au plus) montrés en grand.
export function dress(verse) {
  const all = emojis(verse), seen = new Map(all.map((x) => [x.src, x]));
  return { words: verse.replace(EMOJI_RE, (e) => (EMOJI.has(codeOf(e)) ? ' ' : e)).replace(/\s+/g, ' ').trim().replace(/ (?=[!?:;»])/g, '\u00a0'), emojis: [...seen.values()].slice(0, 3) };
}

// Le texte entier en morceaux : chaînes et émojis, dans l'ordre.
export function pieces(text) {
  const out = []; let at = 0;
  for (const m of text.matchAll(EMOJI_RE)) {
    const code = codeOf(m[0]); if (!EMOJI.has(code)) continue;
    if (m.index > at) out.push(text.slice(at, m.index));
    out.push({ e: m[0], src: `/emoji/${code}.webp` }); at = m.index + m[0].length;
  }
  if (at < text.length) out.push(text.slice(at));
  return out;
}

export const TEXT = {
  fr: {
    title: "Une surprise t'attend 🎁", from: (f, t) => (f ? `${t}, ${f} a pensé à toi` : `${t}, quelqu'un a pensé à toi`),
    open: 'Touche le cadeau', scroll: 'Fais défiler', sky: 'Ce soir, le ciel porte ton prénom',
    wish: 'Fais un vœu…', blow: 'puis passe le doigt sur les flammes pour les souffler',
    mic: 'Souffler pour de vrai', listening: 'Souffle !', denied: 'Micro indisponible : passe le doigt sur les flammes',
    happy: 'Joyeux anniversaire', keep: 'Garde ces mots', replay: 'Revoir la surprise', sound: 'Son',
    cta: ['Et toi, tu penses aux tiens ?', "B-Link te rappelle chaque anniversaire et t'aide à trouver les mots."],
    broken: 'Cette surprise est incomplète', brokenHint: 'Le lien a été coupé en route. Demande à la personne de te le renvoyer.',
  },
  en: {
    title: 'A surprise is waiting 🎁', from: (f, t) => (f ? `${t}, ${f} was thinking of you` : `${t}, someone was thinking of you`),
    open: 'Tap the gift', scroll: 'Scroll', sky: 'Tonight, the sky wears your name',
    wish: 'Make a wish…', blow: 'then swipe over the flames to blow them out',
    mic: 'Blow for real', listening: 'Blow!', denied: 'No microphone: swipe over the flames',
    happy: 'Happy birthday', keep: 'Keep these words', replay: 'Watch it again', sound: 'Sound',
    cta: ['What about the people you love?', 'B-Link reminds you of every birthday and helps you find the words.'],
    broken: 'This surprise is incomplete', brokenHint: 'The link was cut along the way. Ask the sender to share it again.',
  },
};
