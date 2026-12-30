import 'dart:io';

import 'package:b_link/utils/avatar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every face exists in every skin tone, in the app and on the site', () {
    for (final f in Avatar.faces) {
      for (var t = 1; t <= Avatar.tones; t++) {
        final a = Avatar(f, tone: t);
        expect(File(a.asset).existsSync(), isTrue, reason: a.asset);
        expect(
          File('hosting/avatars/$f.$t.webp').existsSync(),
          isTrue,
          reason: a.asset,
        );
      }
    }
  });

  test('a code reads back as the same avatar', () {
    for (final f in Avatar.faces) {
      for (var b = 0; b < Avatar.backdrops.length; b++) {
        final a = Avatar(f, tone: 1 + b % 5, backdrop: b);
        expect(Avatar.parse(a.code), a);
        expect(Avatar.fromContactImage(a.contactImage), a);
      }
    }
  });

  test('anything else is refused', () {
    for (final bad in [
      null, '', 'woman', 'woman.0.0', 'woman.6.0', 'woman.1.8', //
      'nobody.1.1', '../woman.1.1', 'woman.1.1 ', 'https://x.y/a.png',
    ]) {
      expect(Avatar.parse(bad), isNull, reason: '$bad');
    }
    expect(Avatar.isContactImage('/data/contact_photos/1.jpg'), isFalse);
  });
}
