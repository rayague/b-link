import 'dart:io';

import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/models/user_profile.dart';
import 'package:b_link/providers/auth_provider.dart';
import 'package:b_link/providers/contact_provider.dart';
import 'package:b_link/providers/locale_provider.dart';
import 'package:b_link/providers/profile_provider.dart';
import 'package:b_link/providers/theme_provider.dart';
import 'package:b_link/screens/settings_screen.dart';
import 'package:b_link/services/analytics_service.dart';
import 'package:b_link/services/reminder_settings.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/utils/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../contact_provider_test.dart' show FakeDB, FakeNotif;

/// Compte les reprogrammations et retient la langue demandée.
class _Notif extends FakeNotif {
  final List<String> rescheduled = [];
  @override
  Future<void> rescheduleAllReminders(List contacts, String locale) async =>
      rescheduled.add(locale);
}

/// Chaque réglage est actionné comme par l'utilisateur, et son effet
/// vérifié : ce qui change à l'écran, ce qui est mémorisé, ce qui est
/// reprogrammé.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  late _Notif notif;
  late List<MethodCall> launched, shared;

  setUpAll(() => Firebase.initializeApp());

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      LocaleProvider.prefsKey: 'fr',
      'user_profile_json': UserProfile(
              name: 'Ray Ague', birthDate: DateTime(2003, 11, 22))
          .toEncodedJson(),
      AnalyticsService.consentPrefsKey: false,
    });
    await AnalyticsService().loadConsent();
    notif = _Notif();
    launched = [];
    shared = [];
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 5200); // tout l'écran visible
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/share'), (call) async {
      shared.add(call);
      return 'ok';
    });
    for (final name in const [
      'plugins.flutter.io/url_launcher',
      'plugins.flutter.io/url_launcher_android',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        launched.add(call);
        return true;
      });
    }
    final profile = ProfileProvider();
    await profile.loadLocal();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider.value(value: profile),
        ChangeNotifierProvider(
            create: (_) => ContactProvider.test(db: FakeDB(), notif: notif)),
      ],
      child: Builder(
        builder: (context) => MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: context.watch<ThemeProvider>().mode,
          locale: context.watch<LocaleProvider>().locale,
          supportedLocales: const [Locale('en'), Locale('fr')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const SettingsScreen(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> openReminders(WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.text("Rappels d'anniversaire"));
    await tester.pumpAndSettle();
  }

  Brightness shown(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(ListView).first)).brightness;

  Future<SharedPreferences> prefs() => SharedPreferences.getInstance();

  testWidgets('theme: applied at once and remembered', (tester) async {
    await open(tester);
    expect(shown(tester), Brightness.light);
    await tester.tap(find.text('Sombre'));
    await tester.pumpAndSettle();
    expect(shown(tester), Brightness.dark);
    expect((await prefs()).getString(ThemeProvider.prefsKey), 'dark');
    await tester.tap(find.text('Système'));
    await tester.pumpAndSettle();
    expect((await prefs()).getString(ThemeProvider.prefsKey), 'system');
    await tester.tap(find.text('Clair'));
    await tester.pumpAndSettle();
    expect(shown(tester), Brightness.light);
  });

  testWidgets('language: texts, memory and reminders follow', (tester) async {
    await open(tester);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect((await prefs()).getString(LocaleProvider.prefsKey), 'en');
    expect(notif.rescheduled.last, 'en');
    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(find.text('Paramètres'), findsOneWidget);
    expect(notif.rescheduled.last, 'fr');
  });

  testWidgets('reminders: each choice is saved and rescheduled',
      (tester) async {
    await openReminders(tester);
    await tester.tap(find.text('1 semaine avant'));
    await tester.pumpAndSettle();
    expect((await ReminderSettings.load()).offsets, {0, 1, 7});
    await tester.tap(find.text('La veille'));
    await tester.pumpAndSettle();
    expect((await ReminderSettings.load()).offsets, {0, 7});
    expect(notif.rescheduled, hasLength(2));

    // Relance du soir.
    await tester.tap(find.text('Relance du soir'));
    await tester.pumpAndSettle();
    expect((await ReminderSettings.load()).eveningNudge, isFalse);
    expect(notif.rescheduled, hasLength(3));

    // Sans aucun rappel, l'écran prévient.
    await tester.tap(find.text('1 semaine avant'));
    await tester.tap(find.text('Le jour même'));
    await tester.pumpAndSettle();
    expect((await ReminderSettings.load()).isEmpty, isTrue);
    expect(find.byIcon(Icons.notifications_paused_outlined), findsOneWidget);
  });

  testWidgets('reminder time: picked, shown and saved', (tester) async {
    await openReminders(tester);
    await tester.tap(find.text('Heure des rappels'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    final s = await ReminderSettings.load();
    expect((s.hour, s.minute), (9, 0));
    expect(notif.rescheduled, hasLength(1));
  });

  testWidgets('usage statistics: consent can be given and withdrawn',
      (tester) async {
    await open(tester);
    final toggle = find.byWidgetPredicate((w) => w is Switch).last;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(AnalyticsService().consent, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(AnalyticsService().consent, isFalse);
    expect((await prefs()).getBool(AnalyticsService.consentPrefsKey), isFalse);
  });

  testWidgets('recommend: the message carries a link', (tester) async {
    await open(tester);
    await tester.tap(find.text("Recommander l'application"));
    await tester.pumpAndSettle();
    final text = (shared.single.arguments as Map)['text'] as String;
    expect(text, contains(AppLinks.invite));
    expect(text, isNot(contains('{')));
  });

  testWidgets('blocked profiles: the list opens', (tester) async {
    await open(tester);
    await tester.tap(find.text('Profils bloqués'));
    await tester.pumpAndSettle();
    expect(find.text('Profils bloqués'), findsNWidgets(2));
  });

  testWidgets('sign out and delete: nothing happens without confirmation',
      (tester) async {
    await open(tester);
    for (final (button, title) in const [
      ('Se déconnecter', 'Se déconnecter ?'),
      ('Supprimer mon compte', 'Supprimer votre compte ?'),
    ]) {
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
    }
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect((await prefs()).getString('user_profile_json'), isNotNull);
  });

  testWidgets('each long topic has its own page', (tester) async {
    await open(tester);
    expect(find.byType(FilterChip), findsNothing);
    await tester.tap(find.text('Notifications de la communauté'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelles rencontres'), findsOneWidget);
  });

  test('every page the app links to exists in hosting/', () {
    for (final url in const [
      AppLinks.privacy,
      AppLinks.deleteAccount,
      AppLinks.invite,
    ]) {
      final path = Uri.parse(url).path;
      final file = path.isEmpty ? '/index' : path;
      expect(File('hosting$file.html').existsSync(), isTrue, reason: url);
    }
  });
}
