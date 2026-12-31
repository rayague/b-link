/**
 * Notification « une rencontre se prépare près de chez vous » : règles pures,
 * testables sans Firebase.
 */

/** Au plus une notification de ce type par jour et par personne. */
const MEETUP_NOTIFY_INTERVAL_MS = 24 * 60 * 60 * 1000;
/** Personnes prévenues au plus pour une rencontre. */
const MAX_RECIPIENTS = 500;

const toMillis = (v) => {
  if (!v) return null;
  if (typeof v.toMillis === 'function') return v.toMillis();
  if (v instanceof Date) return v.getTime();
  return typeof v === 'number' ? v : null;
};

const parseKey = (key) => {
  const m = /^(\d\d)-(\d\d)$/.exec(key || '');
  return m ? Date.UTC(2000, Number(m[1]) - 1, Number(m[2])) : null;
};

/** 'day', 'week' (3 jours près), 'month' ou null (même calcul que l'app). */
function closeness(a, b) {
  if (a === b) return parseKey(a) === null ? null : 'day';
  const x = parseKey(a);
  const y = parseKey(b);
  if (x === null || y === null) return null;
  const days = Math.round(Math.abs(x - y) / 86400000);
  if (Math.min(days, 366 - days) <= 3) return 'week';
  return a.slice(0, 2) === b.slice(0, 2) ? 'month' : null;
}

/** Âge révolu à partir d'une date ISO, ou null. */
function ageOn(birthDate, now) {
  const m = /^(\d{4})-(\d\d)-(\d\d)/.exec(birthDate || '');
  if (!m) return null;
  const d = new Date(now);
  const today = d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate();
  return Math.floor((today - (Number(m[1]) * 10000 + Number(m[2]) * 100 + Number(m[3]))) / 10000);
}

/**
 * Faut-il prévenir ce destinataire (document users/{uid}) ?
 */
function shouldNotifyMeetup(recipient, event, now) {
  if (!recipient || !recipient.uid || recipient.uid === event.creatorUid) return false;
  if (recipient.notifyMeetups === false) return false;
  const near = closeness(event.birthDayKey, recipient.birthDayKey);
  if (!near) return false;
  // Choix précis (lib/services/community_alerts.dart) : les anniversaires et
  // les lieux coupés. Absent : tout est accepté.
  const off = Array.isArray(recipient.meetupAlertsOff) ? recipient.meetupAlertsOff : [];
  if (off.includes(near) || off.includes(event.online === true ? 'online' : 'city')) return false;
  if (event.adultsOnly === true) {
    const age = ageOn(recipient.birthDate, now);
    if (age === null || age < 18) return false;
  }
  const last = toMillis(recipient.lastMeetupNotifiedAt);
  return last === null || now - last >= MEETUP_NOTIFY_INTERVAL_MS;
}

/**
 * Texte de la notification. Jamais le titre de la rencontre : c'est un texte
 * libre, qui n'a pas à s'afficher sur l'écran verrouillé d'inconnus.
 */
function meetupMessage(lang, near, online) {
  if (lang === 'fr') {
    const who = {
      day: 'qui partage votre jour d\'anniversaire',
      week: 'dont l\'anniversaire tombe à quelques jours du vôtre',
      month: 'qui fête son anniversaire le même mois que vous',
    }[near];
    return online
      ? { title: 'Une rencontre en ligne vous attend 🥳',
        body: `Quelqu'un ${who} vous invite à fêter ça ensemble, où que vous soyez ! 🌍✨` }
      : { title: 'Une rencontre se prépare près de chez vous 🎉',
        body: `Quelqu'un ${who} organise un moment à partager. Il reste des places ! 🥂💛` };
  }
  const who = {
    day: 'born on the same day as you',
    week: 'whose birthday is only days from yours',
    month: 'celebrating in the same month as you',
  }[near];
  return online
    ? { title: 'An online meetup is waiting for you 🥳',
      body: `Someone ${who} is inviting you to celebrate together, wherever you are! 🌍✨` }
    : { title: 'A meetup is coming up near you 🎉',
      body: `Someone ${who} is planning a moment to share. There are still spots left! 🥂💛` };
}

module.exports = {
  MEETUP_NOTIFY_INTERVAL_MS, MAX_RECIPIENTS,
  closeness, ageOn, shouldNotifyMeetup, meetupMessage,
};
