import 'dart:convert';
import 'dart:io';

import 'package:b_link/services/home_widget_service.dart';
import 'package:b_link/models/contact.dart';
import 'package:b_link/utils/avatar.dart';
import 'package:b_link/utils/call_name.dart';
import 'package:b_link/utils/card_mood.dart';
import 'package:b_link/utils/surprise_link.dart';
import 'package:b_link/utils/whatsapp.dart';
import 'package:flutter_test/flutter_test.dart';

/// Relit un lien comme le fait web/surprise/data.js.
Map<String, dynamic> _read(Uri link) {
  final data = link.fragment;
  return jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(data))))
      as Map<String, dynamic>;
}

void main() {
  test('the whole surprise travels in the link, after the #', () {
    final link = const Surprise(
      to: ' Léa ',
      message: 'Joyeux anniversaire 🎂\nà très vite !',
      from: 'Ray',
      mood: CardMood.friends,
    ).link;
    expect(link.path, '/s');
    expect(link.hasQuery, isFalse); // rien n'est envoyé au serveur
    expect(_read(link), {
      't': 'Léa',
      'm': 'Joyeux anniversaire 🎂\nà très vite !',
      'f': 'Ray',
      'k': 'friends',
      'l': 'fr',
    });
    // Aucun caractère qu'une messagerie couperait en fin de lien.
    expect(link.fragment, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
  });

  test('the sender\'s avatar travels as a code the page knows', () {
    const s = Surprise(
      to: 'A',
      message: 'B',
      avatar: Avatar('scarf', tone: 5, backdrop: 3),
    );
    expect(_read(s.link)['a'], 'scarf.5.3');
    final js = File('web/surprise/data.js').readAsStringSync();
    for (final f in Avatar.faces) {
      expect(js, contains("'$f'"));
    }
    for (final (top, _) in Avatar.backdrops) {
      expect(
        js,
        contains('#${(top & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}'),
      );
    }
  });

  test('a very long message is cut without breaking an emoji', () {
    final m = _read(Surprise(to: 'A', message: '${'a' * 899}🎂🎂').link)['m'];
    expect(m, 'a' * 899);
  });

  test('the link survives the WhatsApp message', () {
    final link = const Surprise(to: 'Léa', message: 'Bises').link;
    final wa = whatsappUri('Ouvre : $link');
    expect(wa.queryParameters['text'], 'Ouvre : $link');
  });

  test('the page knows every mood and the same limits', () {
    final js = File('web/surprise/data.js').readAsStringSync();
    for (final m in CardMood.values) {
      expect(js, contains(m.name), reason: m.name);
    }
    expect(js, contains('clean(d.m, ${Surprise.maxMessage})'));
    expect(js, contains('clean(d.t, ${Surprise.maxName})'));
  });

  test('messages use the everyday name', () {
    expect(callName('Léa Bernard'), 'Léa');
    expect(callName('Tonton Paul'), 'Tonton Paul');
    expect(callName('Mme. Dossou'), 'Mme. Dossou');
    expect(callName('Grand-mère'), 'Grand-mère');
    expect(callName('  Maman '), 'Maman');
    expect(callName(''), '');
  });

  test('home widget data: names and dates only', () {
    final json =
        jsonDecode(
              HomeWidgetService.encode([
                Contact(
                  name: 'Léa',
                  date: '2000-03-21',
                  relation: 'FRIEND',
                  phone: '0197123456',
                  notes: 'un vélo',
                ),
                Contact(
                  name: 'Papi',
                  date: '0004-02-29',
                  relation: 'GRAND-FATHER',
                ),
                Contact(name: 'X', date: 'invalide', relation: 'FRIEND'),
              ], 'fr'),
            )
            as Map;
    expect(json, {
      'lang': 'fr',
      'people': [
        {'n': 'Léa', 'm': 3, 'd': 21, 'y': 2000},
        {'n': 'Papi', 'm': 2, 'd': 29},
      ],
    });
  });
}
