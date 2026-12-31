import 'dart:io';

import 'package:b_link/services/firebase_sync_service.dart';
import 'package:b_link/services/message_composer.dart';
import 'package:b_link/services/message_parser.dart';
import 'package:b_link/services/message_repository.dart';
import 'package:b_link/services/message_turns.dart';
import 'package:b_link/utils/relations.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Les messages d'anniversaire sont vivants et ne se répètent pas.
class _Cloud implements MessageTurnsRemote {
  Map<String, int> saved = const {};
  bool offline = false;
  @override
  String? get account => 'compte-1';
  @override
  Future<Map<String, int>> load() async =>
      offline ? throw 'hors ligne' : saved;
  @override
  Future<void> save(Map<String, int> turns) async => saved = {...turns};
}

bool _prime(int n) {
  for (var i = 2; i * i <= n; i++) {
    if (n % i == 0) return false;
  }
  return n > 1;
}

// ignore: valid_regexps
final _emoji = RegExp(r'\p{Extended_Pictographic}', unicode: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MessageRepository.forget();
  });

  for (final lang in ['fr', 'en']) {
    final content = File('assets/messages_$lang.txt').readAsStringSync();
    final composer = MessageComposer.parse(content);
    String at(int turn, {String relation = 'FRIEND', int seed = 42}) =>
        composer.compose(
            relation: relation,
            name: 'Léa',
            seed: seed,
            turn: turn,
            heartTurn: turn);

    group('bank $lang', () {
      test('part counts are distinct primes, so nothing lines up twice', () {
        final counts = {
          for (final p in MessageComposer.parts)
            p: parseMessagesFile(content).where((m) => m.relation == p).length,
        };
        expect(counts.values.every(_prime), isTrue, reason: '$counts');
        expect(counts.values.toSet().length, counts.length, reason: '$counts');
        expect(composer.cycle, greaterThan(15000));
      });

      test('every piece is a full sentence that ends with an emoji', () {
        for (final m in parseMessagesFile(content)) {
          final emoji = _emoji.allMatches(m.text).toList();
          expect(emoji, isNotEmpty, reason: m.text);
          final before = m.text.substring(0, emoji.first.start).trimRight();
          expect(before, matches(RegExp(r'[.!?…]$')), reason: m.text);
          if (m.relation == 'opening') {
            expect(m.text, contains('{name}'));
            expect(m.text.toLowerCase(),
                contains(lang == 'fr' ? 'anniversaire' : 'happy birthday'));
          }
        }
      });

      test('a whole lifetime of messages without a single repeat', () {
        // 50 proches, 80 ans, et trois idées refusées à chaque fois.
        final seen = <String>{};
        for (var i = 0; i < 16000; i++) {
          final text = at(i, relation: kRelations[i % kRelations.length]);
          expect(seen.add(text), isTrue, reason: 'répété au $i : $text');
        }
      });

      test('back to back messages share no sentence', () {
        final pieces = [for (final m in parseMessagesFile(content)) m.text];
        List<String> used(String text) => [
              for (final p in pieces)
                if (text.contains(p.replaceAll('{name}', 'Léa'))) p,
            ];
        for (var i = 0; i < 200; i++) {
          final a = used(at(i));
          expect(a.length, greaterThanOrEqualTo(4));
          expect(a.where(used(at(i + 1)).contains), isEmpty);
        }
      });

      test('messages stay within the surprise page limit', () {
        for (final r in kRelations) {
          for (var i = 0; i < 300; i++) {
            final text = at(i, relation: r);
            expect(text.length, inInclusiveRange(120, 700));
            expect(text, isNot(contains('{')));
          }
        }
      });
    });
  }

  test('two people do not get the same messages in the same order', () {
    final c = MessageComposer.parse(
        File('assets/messages_fr.txt').readAsStringSync());
    String first(String uid) => c.compose(
        relation: 'FRIEND',
        name: 'Léa',
        seed: MessageComposer.hash(uid),
        turn: 0,
        heartTurn: 0);
    expect({for (var i = 0; i < 40; i++) first('user-$i')}.length,
        greaterThan(35));
  });

  test('progress survives a new phone', () async {
    final cloud = _Cloud();
    final repo = MessageRepository(remote: cloud);
    final before = [
      for (var i = 0; i < 5; i++)
        await repo.getRandomForRelation('SISTER', 'Léa', lang: 'fr'),
    ];
    await Future<void>.delayed(Duration.zero);
    expect(cloud.saved, {'n': 5, 'sister': 5});

    SharedPreferences.setMockInitialValues({}); // téléphone neuf
    MessageRepository.forget();
    final after =
        await MessageRepository(remote: cloud).getRandomForRelation('SISTER', 'Léa', lang: 'fr');
    expect(before, isNot(contains(after)));
    await Future<void>.delayed(Duration.zero);
    expect(cloud.saved['n'], 6);
  });

  test('works offline and without an account', () async {
    final offline = _Cloud()..offline = true;
    final a = await MessageRepository(remote: offline)
        .getRandomForRelation('FRIEND', 'Bob');
    final b = await MessageRepository().getRandomForRelation('zzz', 'Bob');
    expect(a, contains('Bob'));
    expect(b, contains('Bob'));
    expect(a, isNot(b));
  });

  test('simultaneous requests get different messages', () async {
    final repo = MessageRepository();
    final all = await Future.wait([
      for (var i = 0; i < 6; i++)
        repo.getRandomForRelation('MOTHER', 'Maman', lang: 'fr'),
    ]);
    expect(all.toSet().length, 6);
  });

  test('progress is stored next to the private profile, without erasing it',
      () async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc('u1').set({'name': 'Ray'});
    final service = FirebaseSyncService(
        firestore: db,
        auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1')));
    await service.save({'n': 3, 'grand-son': 1});
    expect(await service.load(), {'n': 3, 'grand-son': 1});
    expect((await db.collection('users').doc('u1').get())['name'], 'Ray');
  });
}
