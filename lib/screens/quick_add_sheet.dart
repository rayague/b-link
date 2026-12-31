import 'dart:async';
import 'dart:math' as math;

import 'package:country_picker/country_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import '../utils/quiet_logs.dart';
import '../firebase_options.dart';
import '../l10n/app_localizations.dart';
import '../models/contact.dart';
import '../providers/auth_provider.dart';
import '../providers/contact_provider.dart';
import '../providers/locale_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/theme_provider.dart';
import '../services/analytics_service.dart';
import '../services/contact_photo_store.dart';
import '../services/presence_service.dart';
import '../theme/app_theme.dart';
import '../utils/birthday.dart';
import '../utils/birthday_labels.dart';
import '../utils/call_name.dart';
import '../widgets/contact_form.dart';
import '../widgets/emoji3d.dart';

/// Lance la feuille d'ajout rapide, seule, par-dessus l'app en cours.
void runQuickAdd() {
  silenceLogsInRelease();
  WidgetsFlutterBinding.ensureInitialized();
  Future<QuickAddRequest> prepare() async {
    final request = QuickAddRequest.read();
    try {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
    } catch (e) {
      debugPrint('⚠️ Firebase indisponible: $e');
    }
    await AnalyticsService().loadConsent();
    await ContactPhotoStore.prepare();
    return request;
  }

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ChangeNotifierProvider(create: (_) => AuthProvider()),
      ChangeNotifierProvider(create: (_) => ContactProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
    ],
    child: _QuickAddApp(request: prepare()),
  ));
}

class _QuickAddApp extends StatelessWidget {
  final Future<QuickAddRequest> request;
  const _QuickAddApp({required this.request});

  static final _light = AppTheme.light();
  static final _dark = AppTheme.dark();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: context.watch<ThemeProvider>().mode,
      locale: context.watch<LocaleProvider>().locale,
      supportedLocales: const [Locale('en'), Locale('fr')],
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        CountryLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: FutureBuilder(
        future: request,
        builder: (context, s) => s.hasData
            ? QuickAddSheet(
                request: s.data!,
                signedIn: context.read<AuthProvider>().isRegistered,
                onClose: () =>
                    QuickAddRequest.channel.invokeMethod<void>('close'),
                onOpenApp: (route) => QuickAddRequest.channel
                    .invokeMethod<void>('openApp', route),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// La feuille : ce qu'on a compris du texte, déjà rempli ; il ne reste qu'à
/// valider.
class QuickAddSheet extends StatefulWidget {
  final QuickAddRequest request;
  final bool signedIn;
  final VoidCallback onClose;
  final void Function(String? route) onOpenApp;

  const QuickAddSheet({
    super.key,
    required this.request,
    required this.signedIn,
    required this.onClose,
    required this.onOpenApp,
  });

  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<QuickAddSheet>
    with TickerProviderStateMixin {
  late final _in = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      reverseDuration: const Duration(milliseconds: 240));
  late final _float = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3600));
  Contact? _saved;

  /// Déjà enregistrée sous ce nom : on la met à jour au lieu d'un doublon.
  Contact? _existing;
  bool _ready = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!MediaQuery.of(context).disableAnimations) _float.repeat();
    if (widget.signedIn) {
      final contacts = context.read<ContactProvider>();
      try {
        await contacts.loadContacts(
            locale: context.read<LocaleProvider>().locale.languageCode,
            syncWithFirebase: false,
            schedule: false);
      } catch (_) {}
      final name = widget.request.name?.toLowerCase();
      for (final c in contacts.contacts) {
        if (c.name.trim().toLowerCase() == name) _existing = c;
      }
    }
    if (!mounted) return;
    setState(() => _ready = true);
    unawaited(_in.forward());
  }

  @override
  void dispose() {
    _in.dispose();
    _float.dispose();
    super.dispose();
  }

  Future<void> _close([String? route, bool openApp = false]) async {
    if (_closing) return;
    _closing = true;
    FocusScope.of(context).unfocus();
    await _in.reverse();
    openApp ? widget.onOpenApp(route) : widget.onClose();
  }

  Future<void> _save(Contact draft) async {
    final provider = context.read<ContactProvider>();
    final locale = context.read<LocaleProvider>().locale.languageCode;
    if (_existing != null) {
      await provider.updateContact(draft, locale: locale);
    } else {
      await provider.addContact(draft, locale: locale);
    }
    if (!mounted) return;
    unawaited(HapticFeedback.mediumImpact());
    setState(() => _saved = draft);
    await Future<void>.delayed(const Duration(milliseconds: 2100));
    if (mounted) await _close();
  }

  /// Fiche de départ : ce que le message disait, sur la fiche connue s'il y
  /// en a une.
  Contact get _draft {
    final r = widget.request;
    final b = r.birth;
    String two(int n) => n.toString().padLeft(2, '0');
    final date = b == null
        ? null
        : '${b.year.toString().padLeft(4, '0')}-${two(b.month)}-${two(b.day)}';
    final known = _existing;
    if (known != null) {
      // Une année déjà connue n'est pas remplacée par « inconnue ».
      final old = parseBirthDate(known.date);
      final keep = date == null || (b!.year == unknownBirthYear && old != null && old.month == b.month && old.day == b.day);
      return known.copyWith(date: keep ? null : date);
    }
    return Contact(
        name: r.name ?? '', date: date ?? '', relation: 'FRIEND', phone: r.phone);
  }

  @override
  Widget build(BuildContext context) {
    final slide = CurvedAnimation(
        parent: _in, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        body: !_ready
            ? const SizedBox.shrink()
            : Stack(
                children: [
                  Positioned.fill(
                    child: Semantics(
                      button: true,
                      label: AppLocalizations.of(context).translate('close'),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _close,
                        child: FadeTransition(
                          opacity: _in,
                          child: const ColoredBox(color: Color(0x8C0E1018)),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: AnimatedBuilder(
                      animation: slide,
                      builder: (context, child) => FractionalTranslation(
                          translation: Offset(0, 1.1 * (1 - slide.value)),
                          child: child),
                      child: _card(context),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final g = Glass.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.m, 60, Space.m, Space.m),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: g.fillStrong.withValues(alpha: 1),
                  borderRadius: BorderRadius.circular(Radii.sheet + 4),
                  border: Border.all(color: g.border),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x59000000),
                        blurRadius: 50,
                        offset: Offset(0, 20)),
                  ],
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.bottomCenter,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                          Space.page, 62, Space.page, Space.page),
                      child: !widget.signedIn
                          ? _signedOut(context)
                          : _saved != null
                              ? _done(context, _saved!)
                              : _form(context),
                    ),
                  ),
                ),
              ),
              Positioned(
                  top: -52, left: 0, right: 0, child: Center(child: _hero())),
              if (_saved != null)
                Positioned.fill(
                  top: -160,
                  child: IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 1700),
                      builder: (_, v, _) =>
                          CustomPaint(painter: ConfettiPainter(v)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Le gâteau 3D qui dépasse de la feuille.
  Widget _hero() {
    final code = _saved != null ? Emoji3D.partyFace : Emoji3D.cake;
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        final a = _float.value * 2 * math.pi;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.002)
            ..translateByDouble(0, 4 * math.sin(a), 0, 1)
            ..rotateY(0.28 * math.sin(a))
            ..rotateZ(0.05 * math.cos(a)),
          child: child,
        );
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        transitionBuilder: (child, a) => ScaleTransition(
            scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
            child: child),
        child: Emoji3D(code, key: ValueKey(code), size: 104),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final name = widget.request.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          name == null
              ? l10n.translate('quickAddTitle')
              : withName(l10n.translate('quickAddTitleFor'), callName(name)),
          style: t.headlineSmall,
          textAlign: TextAlign.center,
        ),
        if (widget.request.text.isNotEmpty) ...[
          const SizedBox(height: Space.m),
          _Quote(widget.request.text),
        ],
        if (_existing != null) ...[
          const SizedBox(height: Space.m),
          Text(
            l10n
                .translate('quickAddKnown')
                .replaceAll('{name}', _existing!.name),
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: Space.l),
        ContactForm(
          compact: true,
          initial: _draft,
          submitLabel: l10n.translate('save'),
          onSubmit: _save,
        ),
      ],
    );
  }

  Widget _done(BuildContext context, Contact c) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final birth = parseBirthDate(c.date);
    final days = birth == null ? null : daysUntilBirthday(birth, DateTime.now());
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.translate('quickAddDone'),
              style: t.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: Space.s),
          Text(
            days == null
                ? c.name
                : '${c.name} · ${countdownLabel(l10n, days)}',
            style: t.bodyLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Space.xl),
        ],
      ),
    );
  }

  Widget _signedOut(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.translate('quickAddSignInTitle'),
            style: t.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: Space.s),
        Text(l10n.translate('quickAddSignInBody'),
            style: t.bodyMedium, textAlign: TextAlign.center),
        const SizedBox(height: Space.xl),
        FilledButton(
            onPressed: () => _close(null, true),
            child: Text(l10n.translate('openBLink'))),
      ],
    );
  }
}

/// Le message d'origine, avec le mot qui a tout déclenché en évidence.
class _Quote extends StatelessWidget {
  final String text;
  const _Quote(this.text);

  static final _word = RegExp(
      r'(anniversaires?|anniv\w*|annif\w*|birthdays?|b-?days?)',
      caseSensitive: false);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyMedium;
    final m = _word.firstMatch(text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
      decoration: BoxDecoration(
        color: c.secondary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Text.rich(
        TextSpan(
          style: style?.copyWith(fontStyle: FontStyle.italic),
          children: m == null
              ? [TextSpan(text: text)]
              : [
                  TextSpan(text: text.substring(0, m.start)),
                  TextSpan(
                    text: m[0],
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: c.onSurface,
                      backgroundColor: c.secondary.withValues(alpha: 0.32),
                    ),
                  ),
                  TextSpan(text: text.substring(m.end)),
                ],
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// Confettis lancés vers le haut, qui retombent en tournant.
class ConfettiPainter extends CustomPainter {
  final double t;
  const ConfettiPainter(this.t);

  static const _colors = [
    Color(0xFFE8CD86), Color(0xFFF191B0), Color(0xFF8EA2F0), //
    Color(0xFF73CBA4), Color(0xFFFF9F7A), Color(0xFFA78BEA),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final rnd = math.Random(11);
    final from = Offset(size.width / 2, 170);
    for (var i = 0; i < 70; i++) {
      final a = -math.pi / 2 + (rnd.nextDouble() - 0.5) * 2.5;
      final speed = 180 + rnd.nextDouble() * 330;
      final spin = 6 + rnd.nextDouble() * 14;
      final p = from +
          Offset(math.cos(a) * speed * t,
              math.sin(a) * speed * t + 560 * t * t);
      canvas
        ..save()
        ..translate(p.dx, p.dy)
        ..rotate(a + spin * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset.zero,
                width: 11,
                height: 1 + 6 * math.cos(spin * t + i).abs()),
            const Radius.circular(2)),
        Paint()
          ..color = _colors[i % _colors.length]
              .withValues(alpha: (1.6 * (1 - t)).clamp(0.0, 1.0)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ConfettiPainter old) => old.t != t;
}
