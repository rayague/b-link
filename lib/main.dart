import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:country_picker/country_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:provider/provider.dart';

import 'l10n/app_localizations.dart';
import 'providers/theme_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/contact_provider.dart';
import 'services/analytics_service.dart';
import 'services/connectivity_service.dart';
import 'services/contact_photo_store.dart';
import 'services/messaging_service.dart';
import 'services/notification_service.dart';
import 'screens/onboarding_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/list_screen.dart';
import 'screens/contact_detail_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/profile_registration_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/same_day_screen.dart';
import 'screens/zodiac_screen.dart';
import 'screens/meetup_detail_screen.dart';
import 'screens/meetups_screen.dart';
import 'screens/import_contacts_screen.dart';
import 'screens/my_day_screen.dart';
import 'screens/wishes_screen.dart';
import 'screens/constellation_screen.dart';
import 'screens/presence_screen.dart';
import 'screens/quick_add_sheet.dart';
import 'services/presence_service.dart';
import 'providers/profile_provider.dart';
import 'services/background_sync.dart';
import 'widgets/consent_dialog.dart';
import 'theme/app_theme.dart';
import 'utils/quiet_logs.dart';
import 'widgets/ui/components.dart';
import 'widgets/ui/glass.dart';

void main() async {
  silenceLogsInRelease();
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    debugPrint('⚠️ Firebase indisponible: $e');
  }

  // Connectivité (bannière hors ligne). La synchro est gérée par Firestore.
  ConnectivityService().initialize();
  // RGPD : applique le choix enregistré avant tout événement analytics.
  await AnalyticsService().loadConsent();
  await ContactPhotoStore.prepare();

  // Lus avant la première image : ni éclair blanc en sombre, ni textes qui
  // changent de langue sous les yeux.
  runApp(RootApp(
    theme: await ThemeProvider.savedMode(),
    language: await LocaleProvider.savedLanguageCode(),
  ));
}

/// Ajout rapide : une feuille posée par-dessus l'app en cours, dans son
/// propre moteur (QuickAddActivity.kt).
@pragma('vm:entry-point')
void quickAdd() => runQuickAdd();

class RootApp extends StatelessWidget {
  final ThemeMode? theme;
  final String? language;
  const RootApp({super.key, this.theme, this.language});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider(initial: theme)),
        ChangeNotifierProvider(create: (_) => LocaleProvider(initial: language)),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ContactProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ],
      child: const _App(),
    );
  }
}

class _App extends StatelessWidget {
  const _App();

  // Construits une fois : l'app se reconstruit à chaque changement de
  // langue ou de thème.
  static final _light = AppTheme.light();
  static final _dark = AppTheme.dark();

  @override
  Widget build(BuildContext context) {
    final themeProv = Provider.of<ThemeProvider>(context);
    final localeProv = Provider.of<LocaleProvider>(context);

    return MaterialApp(
      title: 'B-Link',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: themeProv.mode,
      locale: localeProv.locale,
      supportedLocales: const [Locale('en'), Locale('fr')],
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        // Noms de pays traduits (sélecteur de pays de résidence).
        CountryLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      navigatorObservers: [
        AnalyticsService().getAnalyticsObserver(), // Analytics tracking
      ],
      home: const EntryPointStateful(),
      routes: {
        '/onboarding': (_) => const OnboardingScreen(),
        '/auth': (_) => const AuthScreen(),
        '/same-day': (_) => const SameDayScreen(),
        '/profile-register': (_) => const ProfileRegistrationScreen(),
        '/list': (_) => const ListScreen(),
        '/detail': (_) => const ContactDetailScreen(),
        ProfileScreen.routeName: (_) => const ProfileScreen(),
        SettingsScreen.routeName: (_) => const SettingsScreen(),
        ZodiacScreen.routeName: (_) => const ZodiacScreen(),
        MeetupsScreen.routeName: (_) => const MeetupsScreen(),
        ImportContactsScreen.routeName: (_) => const ImportContactsScreen(),
        MyDayScreen.routeName: (_) => const MyDayScreen(),
        WishesScreen.routeName: (_) => const WishesScreen(),
        ConstellationScreen.routeName: (_) => const ConstellationScreen(),
        PresenceScreen.routeName: (_) => const PresenceScreen(),
      },
    );
  }
}

class EntryPointStateful extends StatefulWidget {
  const EntryPointStateful({super.key});

  @override
  State<EntryPointStateful> createState() => _EntryPointStatefulState();
}

class _EntryPointStatefulState extends State<EntryPointStateful>
    with WidgetsBindingObserver {
  bool _started = false;
  bool _ready = false;

  /// Première connexion sans réseau : on ne sait pas encore si le compte a
  /// un profil.
  bool _unreachable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _ready) {
      context.read<ContactProvider>().onResume();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      // rappels : rafraîchissement quotidien en arrière-plan (best-effort)
      initializeBackgroundReminders();
      final auth = Provider.of<AuthProvider>(context, listen: false);
      // Si l'utilisateur n'est pas connecté (Firebase), on va à l'onboarding
      if (!auth.isRegistered) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Navigator.of(context).pushReplacementNamed('/onboarding');
        });
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
    }
  }

  /// Affiche l'accueil dès que le profil gardé sur l'appareil est lu ; le
  /// serveur est consulté ensuite, en arrière-plan. Sans profil connu, on
  /// demande au serveur : sans date de naissance l'app n'a pas de sens, et
  /// un compte vraiment nouveau passe par l'inscription.
  Future<void> _bootstrap() async {
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    final contacts = Provider.of<ContactProvider>(context, listen: false);
    final locale = Provider.of<LocaleProvider>(context, listen: false);

    if (await profile.loadLocal()) {
      unawaited(profile.syncNow());
    } else {
      final reliable = await profile.load();
      if (!mounted) return;
      if (profile.profile == null) {
        if (reliable) {
          Navigator.of(context).pushReplacementNamed('/profile-register');
        } else {
          setState(() => _unreachable = true);
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _ready = true;
      _unreachable = false;
    });
    // Seulement les fiches de l'appareil : le compte et les rappels suivent
    // en arrière-plan, sans retarder l'ouverture d'une notification touchée.
    final loading = contacts.loadContacts(
        locale: locale.locale.languageCode,
        syncWithFirebase: false,
        schedule: false);
    // RGPD : demander le consentement aux statistiques (une seule fois),
    // puis l'autorisation des notifications, l'une après l'autre.
    await askAnalyticsConsentIfNeeded(context);
    await loading;
    unawaited(contacts.syncAndSchedule());
    if (!mounted) return;
    await NotificationService().requestPermission();
    if (!mounted) return;

    // Toucher un rappel ouvre la fiche du contact (app ouverte ou lancée
    // depuis la notification).
    final notifications = NotificationService();
    _tapSub ??= notifications.contactTaps.listen(_openContact);
    final launchId = notifications.takeLaunchContactId();
    if (launchId != null) _openContact(launchId);
    final launchRoute = notifications.takeLaunchRoute();
    if (launchRoute != null) _openRoute(launchRoute);

    // Raccourcis de l'icône et suggestions natives.
    await PresenceService().listenRoutes(_openRoute);

    // Notifications push "nouveau jumeau d'anniversaire".
    final messaging = MessagingService();
    _pushSubs.addAll([
      messaging.openRouteRequests.listen(_openRoute),
      notifications.routeTaps.listen(_openRoute),
    ]);
    await messaging.register(locale.locale.languageCode);
  }

  StreamSubscription<int>? _tapSub;
  final List<StreamSubscription<String>> _pushSubs = [];

  void _openRoute(String route) {
    if (!mounted) return;
    if (route.startsWith(MessagingService.meetupRoute)) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => MeetupDetailScreen(
              meetupId: route.substring(MessagingService.meetupRoute.length))));
      return;
    }
    Navigator.of(context).pushNamed(route);
  }

  void _openContact(int contactId) {
    if (!mounted) return;
    final contact =
        Provider.of<ContactProvider>(context, listen: false).byId(contactId);
    if (contact == null) return;
    Navigator.of(context).pushNamed('/detail', arguments: contact);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tapSub?.cancel();
    for (final s in _pushSubs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_unreachable) {
      return AppScaffold(
        showAppBar: false,
        body: Center(
          child: LoadError(onRetry: () {
            setState(() => _unreachable = false);
            _bootstrap();
          }),
        ),
      );
    }
    if (!_ready) {
      return const AmbientBackground(
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final loading = context.select<ContactProvider, bool>((p) => p.loading);
    // Chargement des contacts : un fin liseré en haut plutôt qu'un voile
    // qui bloque tout l'écran.
    return Stack(
      children: [
        const HomeScreen(),
        if (loading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(child: LinearProgressIndicator(minHeight: 2)),
          ),
      ],
    );
  }
}
