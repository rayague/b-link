import 'package:b_link/l10n/app_localizations.dart';
import 'package:b_link/theme/app_theme.dart';
import 'package:b_link/widgets/ui/country_sheet.dart';
import 'package:b_link/widgets/ui/glass.dart';
import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Anglais et thème sombre : ce qui ne se voit pas en français et en clair.
void main() {
  Widget app(Widget home, {String lang = 'fr', bool dark = false}) =>
      MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        locale: Locale(lang),
        supportedLocales: const [Locale('en'), Locale('fr')],
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          CountryLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      );

  // La barre du haut est transparente : Flutter la prenait pour du noir et
  // affichait l'heure et la batterie en blanc sur fond crème.
  for (final dark in [false, true]) {
    for (final bar in [false, true]) {
      testWidgets(
          'barre d\'état lisible (${dark ? 'sombre' : 'clair'}, '
          '${bar ? 'avec' : 'sans'} barre du haut)', (tester) async {
        await tester.pumpWidget(app(
            AppScaffold(
                showAppBar: bar,
                title: const Text('B-Link'),
                body: const SizedBox.expand()),
            dark: dark));
        await tester.pumpAndSettle();
        expect(SystemChrome.latestStyle?.statusBarIconBrightness,
            dark ? Brightness.light : Brightness.dark);
      });
    }
  }

  testWidgets('un pays enregistré suit la langue de l\'app', (tester) async {
    Future<String?> shown(String lang, String? stored) async {
      String? out;
      await tester.pumpWidget(app(
          Builder(builder: (context) {
            out = localizedCountryName(context, stored);
            return const SizedBox();
          }),
          lang: lang));
      await tester.pumpAndSettle();
      return out;
    }

    expect(await shown('en', 'Bénin'), 'Benin');
    expect(await shown('en', 'Allemagne'), 'Germany');
    expect(await shown('fr', 'Germany'), 'Allemagne');
    expect(await shown('en', 'Atlantide'), 'Atlantide');
    expect(await shown('en', ' '), isNull);
  });

  test('singulier et pluriel, en anglais et en français', () {
    final en = AppLocalizations(const Locale('en'));
    final fr = AppLocalizations(const Locale('fr'));
    expect(en.plural('contactsImported', 1), '1 contact imported');
    expect(en.plural('contactsImported', 0), '0 contacts imported');
    expect(en.plural('contactsImported', 3), '3 contacts imported');
    expect(fr.plural('contactsImported', 0), '0 contact importé');
    expect(fr.plural('contactsImported', 2), '2 contacts importés');
    expect(fr.plural('twinsCountDay', 20, shown: '20+'),
        startsWith('20+ personnes'));
  });
}
