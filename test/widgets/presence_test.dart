import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/models/contact.dart';
import 'package:b_link/providers/contact_provider.dart';
import 'package:b_link/providers/locale_provider.dart';
import 'package:b_link/screens/presence_screen.dart';
import 'package:b_link/screens/quick_add_sheet.dart';
import 'package:b_link/services/presence_service.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/utils/birthday.dart';
import 'package:b_link/utils/call_name.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Db {
  final List<Contact> rows;
  _Db(this.rows);
  Future<List<Contact>> getContacts() async => List.of(rows);
  Future<int> insertContact(Contact c) async {
    rows.add(c.copyWith(id: 50 + rows.length));
    return 49 + rows.length;
  }

  Future<int> updateContact(Contact c) async {
    rows[rows.indexWhere((r) => r.id == c.id)] = c;
    return 1;
  }
}

class _Notif {
  Future<void> rescheduleAllReminders(List<Contact> c, String l) async {}
  Future<void> scheduleBirthdayReminders(dynamic c, String l) async {}
}

class _Service extends PresenceService {
  PresenceStatus now;
  final calls = <String>[];
  _Service(this.now);
  @override
  Future<PresenceStatus> status() async => now;
  @override
  Future<void> setMessages(bool on) async {
    calls.add('messages $on');
    now = PresenceStatus(messages: on, restricted: now.restricted);
  }

  @override
  Future<bool> openNotificationAccess() async {
    calls.add('access');
    return true;
  }
}

Widget _app(Widget home, {ContactProvider? contacts}) => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(
            create: (_) =>
                contacts ??
                ContactProvider.test(db: _Db([]), notif: _Notif())),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('fr'),
        supportedLocales: const [Locale('en'), Locale('fr')],
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: MediaQuery(
            data: const MediaQueryData(
                size: Size(400, 900), disableAnimations: true),
            child: home),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Demande d'autorisation des notifications : accordée.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('dexterous.com/flutter/local_notifications'),
            (_) async => true);
  });

  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  group('what another app sends is never trusted', () {
    test('a clean request', () {
      final r = QuickAddRequest.fromMap(
          {'name': ' Awa ', 'month': 3, 'day': 14, 'year': 1998, 'text': 'x'});
      expect(r.name, 'Awa');
      expect(r.birth, DateTime(1998, 3, 14));
    });
    test('unknown year, 29 February included', () {
      final r = QuickAddRequest.fromMap({'month': 2, 'day': 29});
      expect(r.birth, DateTime(unknownBirthYear, 2, 29));
    });
    test('impossible dates, wrong types and huge texts', () {
      expect(QuickAddRequest.fromMap({'month': 2, 'day': 31}).birth, isNull);
      expect(QuickAddRequest.fromMap({'month': 'x', 'day': 3}).birth, isNull);
      final next = DateTime.now().year + 1;
      expect(
          QuickAddRequest.fromMap({'month': 1, 'day': 2, 'year': next})
              .birth!
              .year,
          unknownBirthYear);
      final r = QuickAddRequest.fromMap(
          {'name': 'é' * 5000, 'text': '🎂' * 5000, 'phone': 12});
      expect(r.name!.length, 60);
      expect(r.text.characters.length, 300);
      expect(r.phone, isNull);
    });
  });

  test('French elision', () {
    expect(withName("L'anniversaire de {name}", 'Awa'), "L'anniversaire d'Awa");
    expect(withName("L'anniversaire de {name}", 'Élise'),
        "L'anniversaire d'Élise");
    expect(withName("L'anniversaire de {name}", 'Léa'), "L'anniversaire de Léa");
    expect(withName("{name}'s birthday", 'Awa'), "Awa's birthday");
  });

  testWidgets('only known screens can be opened from outside', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('b_link/route');
    final opened = <String>[];
    for (final route in ['/list', '/settings', 'https://x', null]) {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => route);
      await PresenceService().listenRoutes(opened.add);
    }
    expect(opened, ['/list']);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('one tap saves the birthday found in a message', (tester) async {
    tall(tester);
    final db = _Db([]);
    var closed = false;
    await tester.pumpWidget(_app(
        QuickAddSheet(
            request: QuickAddRequest(
                name: 'Awa',
                birth: DateTime(unknownBirthYear, 3, 14),
                text: "Samedi c'est mon anniversaire"),
            signedIn: true,
            onClose: () => closed = true,
            onOpenApp: (_) {}),
        contacts: ContactProvider.test(db: db, notif: _Notif())));
    await tester.pumpAndSettle();
    expect(find.text("L'anniversaire d'Awa"), findsOneWidget);
    await tester.tap(find.text('Sauvegarder'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining("C'est noté"), findsOneWidget);
    expect(db.rows.single.name, 'Awa');
    expect(parseBirthDate(db.rows.single.date),
        DateTime(unknownBirthYear, 3, 14));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('someone already saved is updated, and keeps their year',
      (tester) async {
    tall(tester);
    final db = _Db([
      Contact(id: 1, name: 'Awa', date: '1998-03-14', relation: 'SISTER')
    ]);
    await tester.pumpWidget(_app(
        QuickAddSheet(
            request: QuickAddRequest(
                name: 'awa', birth: DateTime(unknownBirthYear, 3, 14)),
            signedIn: true,
            onClose: () {},
            onOpenApp: (_) {}),
        contacts: ContactProvider.test(db: db, notif: _Notif())));
    await tester.pumpAndSettle();
    expect(find.textContaining('est déjà dans B-Link'), findsOneWidget);
    await tester.tap(find.text('Sauvegarder'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(db.rows, hasLength(1));
    expect(db.rows.single.date, startsWith('1998-03-14'));
    expect(db.rows.single.relation, 'SISTER');
  });

  testWidgets('signed out: nothing is saved, the app opens', (tester) async {
    tall(tester);
    var opened = false;
    await tester.pumpWidget(_app(QuickAddSheet(
        request: const QuickAddRequest(name: 'Awa'),
        signedIn: false,
        onClose: () {},
        onOpenApp: (_) => opened = true)));
    await tester.pumpAndSettle();
    expect(find.text('Sauvegarder'), findsNothing);
    await tester.tap(find.text('Ouvrir B-Link'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });

  testWidgets('messages are read only after an explicit agreement',
      (tester) async {
    tall(tester);
    final service = _Service(const PresenceStatus(restricted: true));
    await tester.pumpWidget(_app(PresenceScreen(service: service)));
    await tester.pumpAndSettle();
    final toggle = find.byType(Switch).first;
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pumpAndSettle();

    // Refus : rien ne change.
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.textContaining('lit les notifications'), findsOneWidget);
    await tester.tap(find.text('Non merci'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);

    // Accord : activé, puis réglages du téléphone.
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text("J'accepte, activer"));
    await tester.pumpAndSettle();
    expect(service.calls, ['messages true', 'access']);

    // Retour sans l'autorisation : on explique le blocage d'Android 13.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('paramètres restreints'), findsOneWidget);
  });
}
