import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/providers/auth_provider.dart';
import 'package:b_link/screens/auth_screen.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/widgets/globe/linked_earth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  _Auth({this.ok = false, this.lastSignInCancelled = false});
  final bool ok;
  int tries = 0;
  @override
  final bool lastSignInCancelled;
  @override
  Future<bool> signInWithGoogle() async {
    tries++;
    return ok;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  Future<void> open(WidgetTester t, _Auth auth,
      {Size size = const Size(390, 844),
      double text = 1,
      bool still = false,
      String lang = 'fr'}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: Locale(lang),
        supportedLocales: const [Locale('en'), Locale('fr')],
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(text), disableAnimations: still),
            child: child!),
        routes: {
          '/': (_) => const Scaffold(body: Text('accueil')),
          '/auth': (_) => const AuthScreen(),
        },
        initialRoute: '/auth',
      ),
    ));
    await t.runAsync(earth(t).load);
    // La Terre tourne sans fin : pas de pumpAndSettle.
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('one tap signs in', (t) async {
    final auth = _Auth(ok: true);
    await open(t, auth);
    await t.tap(find.text('Continuer avec Google'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(auth.tries, 1);
    expect(find.text('accueil'), findsOneWidget);
  });

  testWidgets('a failure is explained, a cancelled sign-in is not', (t) async {
    final l10n = AppLocalizations(const Locale('fr'));
    for (final cancelled in [false, true]) {
      await t.pumpWidget(const SizedBox());
      await open(t, _Auth(lastSignInCancelled: cancelled));
      await t.tap(find.text('Continuer avec Google'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text(l10n.translate('signInFailed')),
          cancelled ? findsNothing : findsOneWidget);
      expect(find.text('Continuer avec Google'), findsOneWidget,
          reason: 'on peut réessayer');
    }
  });

  testWidgets('everything fits, on any phone and with large text', (t) async {
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(320, 568), 2.0),
      (Size(360, 640), 1.3),
      (Size(844, 390), 1.0),
      (Size(820, 1180), 1.0),
    ]) {
      for (final lang in ['fr', 'en']) {
        await t.pumpWidget(const SizedBox());
        await open(t, _Auth(), size: size, text: text, lang: lang);
        final button = find.byType(OutlinedButton);
        await t.ensureVisible(button);
        await t.pump();
        expect(button.hitTestable(), findsOneWidget, reason: '$size x$text');
        expect(t.takeException(), isNull, reason: '$size x$text');
      }
    }
  });

  testWidgets('reduced motion: a still Earth, two people already linked',
      (t) async {
    await open(t, _Auth(), still: true);
    expect(earth(t).moving, isFalse);
    expect(earth(t).link(0), isNotNull);
  });

  testWidgets('a slow phone stops the Earth, never the screen', (t) async {
    await open(t, _Auth());
    expect(earth(t).moving, isTrue);
    for (var i = 0; i < 45; i++) {
      earth(t).noteRaster(const Duration(milliseconds: 25));
    }
    expect(earth(t).frozen, isTrue);
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
  });

  testWidgets('all around the Earth there is someone to link', (t) async {
    await open(t, _Auth());
    earth(t).link(0);
    final empty = <int>[];
    // Un tour complet.
    for (var n = 1; n < 43; n++) {
      earth(t).showAt(LinkedEarthState.lead + n * LinkedEarthState.cycle);
      final l = earth(t).link(n);
      if (l == null) {
        empty.add(n);
        continue;
      }
      final before = earth(t).link(n - 1);
      expect({l.a, l.b}.intersection({before?.a, before?.b}), isEmpty);
    }
    expect(empty, isEmpty);
  });

  test('the story of a meeting: one face, the thread, then the other', () {
    final start = LinkedEarthState.beat(0.6);
    expect((start.a > 0.9, start.b), (true, 0));
    final met = LinkedEarthState.beat(3);
    expect((met.a, met.b, met.thread, met.alpha), (1, 1, 1, 1));
    expect(LinkedEarthState.beat(LinkedEarthState.cycle).alpha, 0);
  });
}

LinkedEarthState earth(WidgetTester t) =>
    t.state<LinkedEarthState>(find.byType(LinkedEarth));
