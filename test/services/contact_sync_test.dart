import 'package:b_link/models/contact.dart';
import 'package:b_link/models/user_profile.dart';
import 'package:b_link/services/firebase_sync_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  late FirebaseSyncService sync;

  setUp(() {
    db = FakeFirebaseFirestore();
    sync = FirebaseSyncService(
        firestore: db,
        auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'me')));
  });

  Contact lea({int at = 1}) => Contact(
      id: 3,
      uuid: 'u',
      name: 'Léa',
      date: '2000-03-21',
      relation: 'FRIEND',
      notes: 'un vélo',
      wishedYear: 2026,
      imageUri: '/photo.jpg',
      updatedAt: at);

  test('everything but the local id and photo path is kept', () async {
    await sync.saveContact(lea());
    final c = (await sync.getAllContacts())!.contacts.single;
    expect((c.uuid, c.name, c.notes, c.wishedYear, c.updatedAt),
        ('u', 'Léa', 'un vélo', 2026, 1));
    expect(c.id, isNull);
    expect(c.imageUri, isNull);
  });

  test('an avatar follows the account, unlike a photo', () async {
    await sync.saveContact(lea().copyWith(imageUri: 'avatar:woman.4.0'));
    var c = (await sync.getAllContacts())!.contacts.single;
    expect(c.imageUri, 'avatar:woman.4.0');
    // Remplacé par une photo : l'avatar disparaît aussi du compte.
    await sync.saveContact(lea());
    c = (await sync.getAllContacts())!.contacts.single;
    expect(c.imageUri, isNull);
  });

  test('a deleted contact leaves no personal data, only its mark', () async {
    await sync.saveContact(lea());
    await sync.deleteContact('u');
    final doc = await db.doc('users/me/contacts/u').get();
    expect(doc.data()!.keys.toSet(), {'deleted', 'updatedAt', 'lastUpdated'});
    final r = (await sync.getAllContacts())!;
    expect(r.contacts, isEmpty);
    expect(r.deleted.keys, ['u']);
  });

  test('saved again after a deletion, it is really back', () async {
    await sync.deleteContact('u');
    await sync.saveContact(lea());
    final r = (await sync.getAllContacts())!;
    expect(r.contacts.single.name, 'Léa');
    expect(r.deleted, isEmpty);
  });

  test('one unreadable card does not block all the others', () async {
    await sync.saveContact(lea());
    await db.doc('users/me/contacts/broken').set({'name': 12, 'date': true});
    final r = (await sync.getAllContacts())!;
    expect(r.contacts.map((c) => c.name), ['Léa']);
  });

  test('a late profile never lands in the next account', () async {
    final p = UserProfile(
        uid: 'someone-else',
        name: 'A',
        birthDate: DateTime(1990, 5, 1),
        isPublic: true);
    await sync.publishPublicProfile(p);
    expect((await db.collection('public_profiles').get()).docs, isEmpty);
    p.uid = 'me';
    await sync.publishPublicProfile(p);
    expect((await db.doc('public_profiles/me').get()).exists, isTrue);
  });
}
