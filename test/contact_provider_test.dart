import 'dart:async';

import 'package:b_link/services/db_helper.dart';
import 'package:b_link/services/firebase_sync_service.dart';
import 'package:b_link/services/notification_service.dart';
import 'package:b_link/services/reminder_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:b_link/providers/contact_provider.dart';
import 'package:b_link/models/contact.dart';

class FakeDB {
  final List<Map<String,dynamic>> _rows = [];
  Future<void> ensurePhoneColumn() async {}
  Future<List<Contact>> getContacts() async => _rows.map((r) => Contact.fromMap(r)).toList();
  Future<int> insertContact(Contact c) async {
    final id = _rows.length + 1;
    _rows.add({...c.toMap(), 'id': id});
    return id;
  }
  Future<int> updateContact(Contact c) async {
    final idx = _rows.indexWhere((r) => r['id'] == c.id);
    if (idx >= 0) _rows[idx] = c.toMap();
    return 1;
  }
  Future<int> deleteContact(int id) async {
    _rows.removeWhere((r) => r['id'] == id);
    return 1;
  }
}

class FakeNotif {
  final List<int> scheduled = [];
  Future<void> init() async {}
  Future<void> scheduleDaily(int id, String title, String body, int hour, int minute) async { scheduled.add(id); }
  Future<void> scheduleSpecificDate(int id, String title, String body, dynamic dateTime) async { scheduled.add(id); }
  Future<void> cancel(int id) async { scheduled.remove(id); }
  Future<void> scheduleBirthdayReminders(dynamic contact, String locale) async {
    if (contact.id != null) {
      scheduled.add(contact.id);
    }
  }
  Future<void> cancelBirthdayReminders(int contactId) async {
    scheduled.remove(contactId);
  }
  Future<void> cancelAll() async => scheduled.clear();
  Future<void> rescheduleAllReminders(List<Contact> contacts, String locale) async {
    await cancelAll();
    for (final c in contacts) {
      await scheduleBirthdayReminders(c, locale);
    }
  }
}

/// Simule le plugin qui rejette un ID de notification hors 32 bits.
class ThrowingNotif extends FakeNotif {
  @override
  Future<void> scheduleBirthdayReminders(dynamic contact, String locale) async {
    throw ArgumentError('id must fit within the size of a 32-bit integer');
  }
}

/// Enregistre les contacts tels qu'ils sont passés à la programmation.
class RecordingNotif extends FakeNotif {
  final List<int?> ids = [];
  @override
  Future<void> scheduleBirthdayReminders(dynamic contact, String locale) async {
    ids.add(contact.id);
  }
}

class SlowDB extends FakeDB implements DBHelper {
  @override
  Future<void> clearUserData() async => _rows.clear();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class QuietNotif extends FakeNotif implements NotificationService {
  @override
  Future<void> scheduleBirthdayReminders(dynamic contact, String locale,
          {ReminderSettings? settings}) =>
      super.scheduleBirthdayReminders(contact, locale);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Un serveur qui répond quand le test le décide.
class SlowRemote extends FirebaseSyncService {
  final answers = <Completer<RemoteContacts?>>[];
  @override
  bool get isUserAuthenticated => true;
  @override
  Future<RemoteContacts?> getAllContacts() {
    answers.add(Completer());
    return answers.last.future;
  }

  @override
  Future<void> saveContact(Contact contact) async {}
  @override
  Future<void> deleteContact(String uuid) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('signing out during a sync never brings the old contacts back',
      () async {
    final db = SlowDB(), notif = QuietNotif(), remote = SlowRemote();
    final provider =
        ContactProvider(db: db, notif: notif, firebaseSync: remote);
    RemoteContacts of(String name) => RemoteContacts([
          Contact(uuid: name, name: name, date: '1990-05-01', relation: 'FRIEND')
        ], const {});

    final first = provider.loadContacts();
    await pumpEventQueue();
    expect(provider.syncing, isTrue);

    await provider.reset(); // déconnexion, réponse encore attendue
    expect(provider.syncing, isFalse);

    // Le compte suivant se synchronise sans attendre l'ancienne lecture.
    final second = provider.loadContacts();
    await pumpEventQueue();
    expect(remote.answers, hasLength(2));

    remote.answers[0].complete(of('Ancien'));
    await first;
    expect(await db.getContacts(), isEmpty);
    expect(provider.syncing, isTrue); // celle du nouveau compte

    remote.answers[1].complete(of('Nouveau'));
    await second;
    expect(provider.contacts.map((c) => c.name), ['Nouveau']);
    expect(provider.syncing, isFalse);
    expect(notif.scheduled, hasLength(1));
  });

  test('reminders are planned even if the server never answers', () async {
    final db = SlowDB(), notif = QuietNotif();
    await db.insertContact(
        Contact(name: 'Bob', date: '1990-05-01', relation: 'FRIEND'));
    final provider =
        ContactProvider(db: db, notif: notif, firebaseSync: SlowRemote());
    await provider.loadContacts(syncWithFirebase: false, schedule: false);
    expect(provider.contacts, hasLength(1));
    unawaited(provider.syncAndSchedule());
    await pumpEventQueue();
    expect(notif.scheduled, [1]);
  });

  test('a reminder failure never leaves the loading overlay stuck', () async {
    final fakeDb = FakeDB();
    await fakeDb.insertContact(
        Contact(name: 'Bob', date: '1990-05-01', relation: 'friend'));
    final provider = ContactProvider.test(db: fakeDb, notif: ThrowingNotif());

    await provider.loadContacts();

    expect(provider.loading, isFalse);
    expect(provider.contacts.length, 1);
  });

  test('loading contacts reschedules reminders for every contact', () async {
    final fakeDb = FakeDB();
    await fakeDb.insertContact(
        Contact(name: 'Bob', date: '1990-05-01', relation: 'friend'));
    await fakeDb.insertContact(
        Contact(name: 'Eve', date: '1991-06-02', relation: 'friend'));
    final notif = FakeNotif()..scheduled.add(42); // rappel obsolète
    final provider = ContactProvider.test(db: fakeDb, notif: notif);

    await provider.loadContacts();

    expect(notif.scheduled, unorderedEquals([1, 2]));
  });

  test('addContact schedules reminders with the id assigned by the DB',
      () async {
    final notif = RecordingNotif();
    final provider = ContactProvider.test(db: FakeDB(), notif: notif);

    await provider.addContact(
        Contact(name: 'Alice', date: '2000-10-22', relation: 'friend'));

    // Le premier appel est celui d'addContact : il doit déjà avoir l'ID.
    expect(notif.ids.first, 1);
  });

  test('wished: kept for this birthday only, can be undone', () async {
    final provider = ContactProvider.test(db: FakeDB(), notif: FakeNotif());
    await provider.addContact(
        Contact(name: 'Léa', date: '2000-10-22', relation: 'FRIEND'));
    final id = provider.contacts.single.id!;
    final day = DateTime(2026, 10, 23); // le lendemain
    expect(provider.belated(3, now: day).single.$2, 1);

    await provider.setWished(id, true, now: day);
    expect(ContactProvider.isWished(provider.byId(id)!, now: day), isTrue);
    expect(provider.belated(3, now: day), isEmpty);
    expect(
        ContactProvider.isWished(provider.byId(id)!,
            now: DateTime(2027, 10, 22)),
        isFalse);

    await provider.setWished(id, false, now: day);
    expect(provider.belated(3, now: day), hasLength(1));
  });

  test('coming back the next day refreshes the screen and the reminders',
      () async {
    final notif = FakeNotif();
    final provider = ContactProvider.test(db: FakeDB(), notif: notif);
    await provider.addContact(
        Contact(name: 'Léa', date: '2000-10-22', relation: 'FRIEND'));
    notif.scheduled.clear();
    var refreshed = 0;
    provider.addListener(() => refreshed++);

    await provider.onResume(); // même jour
    expect(refreshed, 0);
    await provider.onResume(now: DateTime.now().add(const Duration(days: 1)));
    expect(refreshed, 1);
    expect(notif.scheduled, [1]);
  });

  test('ContactProvider add/update/delete schedules notifications', () async {
    final fakeDb = FakeDB();
    final fakeNotif = FakeNotif();
  final provider = ContactProvider.test(db: fakeDb, notif: fakeNotif);

    await provider.loadContacts();
    expect(provider.contacts.length, 0);

    final c = Contact(name: 'Alice', date: '2000-10-22', relation: 'FRIEND', phone: '123');
    await provider.addContact(c);
    expect(provider.contacts.length, 1);

    final added = provider.contacts.first;
    final updated = Contact(id: added.id, name: 'Alice2', date: added.date, relation: added.relation, phone: added.phone);
    await provider.updateContact(updated);
    expect(provider.contacts.first.name, 'Alice2');

    await provider.deleteContact(added.id!);
    expect(provider.contacts.length, 0);
  });
}
