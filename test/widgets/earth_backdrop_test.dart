import 'dart:math' as math;

import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/widgets/globe/earth_backdrop.dart';
import 'package:b_link/widgets/ui/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// [engine] chargé puis relancé dans l'horloge du test.
  Future<void> show(WidgetTester t, EarthEngine engine,
      {bool still = false, bool active = true}) async {
    Widget page(bool on) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(
              size: const Size(400, 800), disableAnimations: still),
          child: TickerMode(
              enabled: on, child: EarthBackdrop(engine: engine)),
        ));
    await t.pumpWidget(page(false));
    await t.runAsync(engine.load);
    expect(engine.running, isFalse, reason: 'page cachée : rien ne tourne');
    await t.pumpWidget(page(active));
  }

  testWidgets('light theme: no Earth at all', (t) async {
    for (final (theme, earth, count) in [
      (AppTheme.light(), true, 0),
      (AppTheme.dark(), true, 1),
      (AppTheme.dark(), false, 0),
    ]) {
      await t.pumpWidget(MaterialApp(
          theme: theme,
          home: AppScaffold(earth: earth, body: const SizedBox())));
      await t.pumpAndSettle();
      expect(find.byType(EarthBackdrop), findsNWidgets(count));
    }
  });

  testWidgets('it turns, at 30 images a second at most, and fades in', (t) async {
    final e = EarthEngine();
    await show(t, e);
    expect(e.running, isTrue);
    var images = 0;
    e.addListener(() => images++);
    for (var i = 0; i < 120; i++) {
      await t.pump(const Duration(microseconds: 16667)); // 2 s à 60 Hz
    }
    expect(images, inInclusiveRange(50, 61));
    expect(e.fade, 1);
  });

  testWidgets('covered page, reduced motion or no page left: it stops', (t) async {
    final e = EarthEngine();
    await show(t, e, active: false);
    expect(e.running, isFalse);
    expect(e.image, isNotNull);

    await t.pumpWidget(const SizedBox());
    expect(e.image, isNull, reason: 'mémoire rendue');

    final calm = EarthEngine();
    await show(t, calm, still: true);
    expect(calm.running, isFalse);
    expect((calm.image != null, calm.fade), (true, 1.0));
  });

  testWidgets('a phone that struggles keeps a still Earth', (t) async {
    final e = EarthEngine();
    await show(t, e);
    for (var i = 0; i < 60; i++) {
      e.noteRaster(const Duration(milliseconds: 9));
    }
    expect(e.running, isTrue);
    for (var i = 0; i < 60; i++) {
      e.noteRaster(const Duration(milliseconds: 24));
    }
    expect(e.running, isFalse);
    expect(e.image, isNotNull);
  });

  testWidgets('taps and screen readers go straight through', (t) async {
    var taps = 0;
    await t.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: AppScaffold(
            showAppBar: false,
            body: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox.expand()))));
    await t.tapAt(const Offset(700, 500));
    expect(taps, 1);
  });

  test('the first image shows the real time of day', () {
    for (final date in [
      DateTime.utc(2026, 3, 21, 12),
      DateTime.utc(2026, 7, 1, 3, 30),
      DateTime.utc(2026, 12, 31, 20),
    ]) {
      final noon = EarthEngine.subsolar(date).lon;
      final seen = EarthEngine.noonLongitude(EarthEngine.startSpin(date), date);
      expect(math.cos(seen - noon), closeTo(1, 1e-9), reason: '$date');
    }
    expect(EarthEngine.subsolar(DateTime.utc(2026, 6, 21, 12)).lat * 180 / math.pi,
        closeTo(23.44, 0.1));
  });
}
