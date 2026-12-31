const test = require('node:test');
const assert = require('node:assert');
const { closeness, ageOn, shouldNotifyMeetup, meetupMessage, MEETUP_NOTIFY_INTERVAL_MS } = require('./meetups');

const now = Date.UTC(2026, 9, 20, 12);
const event = { creatorUid: 'org', birthDayKey: '10-14', adultsOnly: false };
const bob = { uid: 'bob', birthDayKey: '10-14', birthDate: '2000-10-14T00:00:00.000' };

test('proximité : même jour, 3 jours près (mois et année traversés), même mois', () => {
  assert.equal(closeness('10-14', '10-14'), 'day');
  assert.equal(closeness('10-14', '10-17'), 'week');
  assert.equal(closeness('10-14', '10-18'), 'month');
  assert.equal(closeness('12-31', '01-02'), 'week');
  assert.equal(closeness('02-28', '03-01'), 'week');
  assert.equal(closeness('10-14', '11-14'), null);
  assert.equal(closeness('10-14', undefined), null);
});

test('jamais l\'organisateur, ni qui a coupé ces notifications', () => {
  assert.equal(shouldNotifyMeetup(bob, event, now), true);
  assert.equal(shouldNotifyMeetup({ ...bob, uid: 'org' }, event, now), false);
  assert.equal(shouldNotifyMeetup({ ...bob, notifyMeetups: false }, event, now), false);
  assert.equal(shouldNotifyMeetup({ ...bob, birthDayKey: '03-02' }, event, now), false);
});

test('réglages : chaque choix coupe exactement ce qu\'il annonce', () => {
  const people = { day: '10-14', week: '10-16', month: '10-30' };
  const kinds = ['day', 'week', 'month', 'city', 'online'];
  // Les 32 combinaisons possibles, pour les 3 proximités et les 2 lieux.
  for (let mask = 0; mask < 32; mask++) {
    const off = kinds.filter((_, i) => mask & (1 << i));
    for (const [near, birthDayKey] of Object.entries(people)) for (const online of [true, false]) {
      const wanted = !off.includes(near) && !off.includes(online ? 'online' : 'city');
      const who = { ...bob, birthDayKey, meetupAlertsOff: off };
      assert.equal(shouldNotifyMeetup(who, { ...event, online }, now), wanted, `${near} ${online} [${off}]`);
      assert.equal(shouldNotifyMeetup({ ...who, notifyMeetups: false }, { ...event, online }, now), false);
    }
  }
  assert.equal(shouldNotifyMeetup({ ...bob, meetupAlertsOff: 'abîmé' }, event, now), true);
});

test('au plus une par jour', () => {
  assert.equal(shouldNotifyMeetup({ ...bob, lastMeetupNotifiedAt: new Date(now - 1000) }, event, now), false);
  assert.equal(shouldNotifyMeetup(
    { ...bob, lastMeetupNotifiedAt: new Date(now - MEETUP_NOTIFY_INTERVAL_MS) }, event, now), true);
});

test('18 ans et plus : les plus jeunes ne sont pas prévenus', () => {
  const adults = { ...event, adultsOnly: true };
  assert.equal(ageOn('2008-10-20', now), 18);
  assert.equal(ageOn('2008-10-21', now), 17);
  assert.equal(shouldNotifyMeetup(bob, adults, now), true);
  assert.equal(shouldNotifyMeetup({ ...bob, birthDate: '2009-10-14' }, adults, now), false);
  assert.equal(shouldNotifyMeetup({ ...bob, birthDate: undefined }, adults, now), false);
});

test('messages : dans les deux langues, sans trou', () => {
  const seen = new Set();
  for (const lang of ['fr', 'en']) for (const near of ['day', 'week', 'month']) for (const online of [true, false]) {
    const m = meetupMessage(lang, near, online);
    assert.ok(m.title && m.body && !m.body.includes('undefined'));
    seen.add(m.body);
  }
  assert.equal(seen.size, 12);
});
