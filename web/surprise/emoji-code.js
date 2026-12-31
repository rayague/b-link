// Un émoji complet : couleur de peau, variantes et assemblages compris.
export const EMOJI_RE = /(?:\p{Regional_Indicator}{2}|\p{Extended_Pictographic}(?:\uFE0F|\p{Emoji_Modifier})?(?:\u200D\p{Extended_Pictographic}(?:\uFE0F|\p{Emoji_Modifier})?)*)/gu;
// Nom du fichier : ❤️‍🔥 → 2764-1f525 (la couleur de peau est ignorée).
export const codeOf = (e) => [...e].map((c) => c.codePointAt(0).toString(16)).filter((c) => !/^(fe0f|200d|1f3f[b-f])$/.test(c)).join('-');
