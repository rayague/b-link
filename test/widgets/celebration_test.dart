import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/screens/celebration_screen.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/utils/card_mood.dart';
import 'package:b_link/widgets/celebration/celebration_scene.dart';
import 'package:b_link/widgets/celebration/mood_palette.dart';
import 'package:b_link/widgets/countdown_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget app({bool calm = false, VoidCallback? onAction}) => MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('fr'),
        supportedLocales: const [Locale('en'), Locale('fr')],
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: calm),
            child: child!),
        home: CelebrationScreen(
          name: 'Léa',
          message: 'Que des belles choses.',
          from: 'Ray',
          actionLabel: 'Voir mes vœux',
          onAction: onAction,
        ),
      );

  Future<void> play(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds * 25; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

  testWidgets('swiping over the candles starts the party', (tester) async {
    await tester.pumpWidget(app());
    await play(tester, 2);
    expect(find.text('Faites un vœu…'), findsOneWidget);
    expect(find.text('Que des belles choses.'), findsNothing);

    // Un seul geste, à hauteur des flammes, d'un bord à l'autre du gâteau.
    final size = tester.getSize(find.byType(CelebrationScreen));
    final w = [330.0, size.width * 0.78, size.height * 0.5]
        .reduce((a, b) => a < b ? a : b);
    final base = [size.height * 0.86, size.height - 56]
        .reduce((a, b) => a < b ? a : b);
    final y = base - w * 0.54 + w * 0.02 - w * 0.17 - 14;
    final g = await tester.startGesture(Offset(size.width / 2 - w * 0.3, y));
    for (var i = 0; i <= 20; i++) {
      await g.moveTo(Offset(size.width / 2 + w * (-0.3 + 0.03 * i), y));
    }
    await g.up();
    await play(tester, 3);
    expect(find.text('Que des belles choses.'), findsOneWidget);
    expect(find.text('— Ray'), findsOneWidget);

    await tester.tap(find.text('Revoir'));
    await play(tester, 1);
    expect(find.text('Faites un vœu…'), findsOneWidget);
  });

  testWidgets('less motion: the message is there at once, nothing moves',
      (tester) async {
    var opened = false;
    await tester.pumpWidget(app(calm: true, onAction: () => opened = true));
    await tester.pumpAndSettle(); // se termine : aucune animation en boucle
    expect(find.text('Que des belles choses.'), findsOneWidget);
    await tester.tap(find.text('Voir mes vœux'));
    expect(opened, isTrue);
  });

  test('the scene stays light, however long it plays', () {
    final scene =
        CelebrationScene(palette: MoodPalette.of(CardMood.classic), seed: 1)
          ..resize(const Size(400, 800));
    for (var i = 0; i < CelebrationScene.candleCount; i++) {
      scene.blow(i);
    }
    final watch = Stopwatch()..start();
    for (var i = 0; i < 60 * 60; i++) {
      scene.tick(1 / 60); // une minute à 60 images par seconde
    }
    expect(scene.stage, CelebrationStage.party);
    // Moins de 2 ms par image pour le calcul, même sur cette machine lente.
    expect(watch.elapsedMilliseconds / 3600, lessThan(2));
    scene.dispose();
  });

  test('the ring fills as the day gets closer', () {
    expect(CountdownRing.fill(0), 1);
    expect(CountdownRing.fill(1), greaterThan(0.95));
    for (var d = 1; d < 366; d++) {
      expect(CountdownRing.fill(d), lessThanOrEqualTo(CountdownRing.fill(d - 1)));
      expect(CountdownRing.fill(d), greaterThan(0));
    }
  });
}
