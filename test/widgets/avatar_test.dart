import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/models/contact.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/utils/avatar.dart';
import 'package:b_link/widgets/avatar_picker.dart';
import 'package:b_link/widgets/avatar_view.dart';
import 'package:b_link/widgets/contact_avatar.dart';
import 'package:b_link/widgets/contact_form.dart';
import 'package:b_link/widgets/profile_avatar.dart';
import 'package:b_link/widgets/ui/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {bool calm = false}) => MaterialApp(
  theme: AppTheme.light(),
  locale: const Locale('fr'),
  supportedLocales: const [Locale('en'), Locale('fr')],
  localizationsDelegates: const [
    AppLocalizationsDelegate(),
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, app) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: calm),
    child: app!,
  ),
  home: Scaffold(body: child),
);

void _phone(WidgetTester tester, [Size size = const Size(360, 640)]) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('choosing a face, a skin tone and a background', (tester) async {
    _phone(tester); // petit téléphone : rien ne déborde
    Avatar? chosen;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => chosen = await showAvatarPicker(context),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('curly-m')));
    await tester.tap(find.bySemanticsLabel('Couleur de peau 5'));
    await tester.tap(find.bySemanticsLabel('Fond 3'));
    await _frames(tester);
    await tester.tap(find.text('Utiliser cet avatar'));
    await _frames(tester);
    expect(chosen?.code, 'curly-m.5.2');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a relative can have an avatar instead of a photo', (
    tester,
  ) async {
    _phone(tester, const Size(400, 1200));
    Contact? saved;
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: ContactForm(
            initial: Contact(
              id: 1,
              name: 'Awa',
              date: '1990-05-01',
              relation: 'FRIEND',
            ),
            submitLabel: 'Enregistrer',
            onSubmit: (c) async => saved = c,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(ContactAvatar));
    await _frames(tester);
    await tester.tap(find.text('Choisir un avatar'));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('scarf')));
    await tester.tap(find.text('Utiliser cet avatar'));
    await _frames(tester);
    await tester.tap(find.text('Enregistrer'));
    await _frames(tester);
    expect(Avatar.fromContactImage(saved?.imageUri)?.face, 'scarf');
  });

  testWidgets('without photo: the avatar, or the initial if unknown', (
    tester,
  ) async {
    Future<void> show(String? code) => tester.pumpWidget(
      _app(ProfileAvatar(uid: null, name: 'Awa', avatar: code)),
    );
    await show('woman.4.0');
    expect(find.byType(AvatarView), findsOneWidget);
    await show('inconnu.4.0');
    expect(find.byType(AvatarView), findsNothing);
    expect(find.byType(InitialsAvatar), findsOneWidget);
  });

  testWidgets('nothing moves when the phone asks for less motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const AvatarView(avatar: Avatar('man'), size: 100, animated: true),
        calm: true,
      ),
    );
    await tester.pumpAndSettle(); // n'aboutirait pas avec une boucle
    expect(tester.hasRunningAnimations, isFalse);
  });
}
