import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/notification_service.dart';
import '../services/phone_contacts_service.dart';
import '../services/presence_service.dart';
import '../theme/app_theme.dart';
import '../widgets/emoji3d.dart';
import '../widgets/presence_demo.dart';
import '../widgets/ui/components.dart';
import '../widgets/ui/glass.dart';
import '../widgets/ui/reveal.dart';

/// « B-Link partout » : choisir où l'app se tient prête dans le téléphone.
///
/// La lecture des notifications est sensible : elle est expliquée avant
/// d'être demandée, n'est jamais activée d'office et s'arrête d'un geste.
class PresenceScreen extends StatefulWidget {
  static const routeName = '/everywhere';

  /// Remplaçable dans les tests.
  final PresenceService? service;
  const PresenceScreen({super.key, this.service});

  @override
  State<PresenceScreen> createState() => _PresenceScreenState();
}

class _PresenceScreenState extends State<PresenceScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _service = widget.service ?? PresenceService();
  late final _demo = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 7600));
  PresenceStatus? _status;

  /// Parti régler l'autorisation : on finit l'activation au retour.
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _demo
        ..stop()
        ..value = PresenceDemo.still;
    } else if (!_demo.isAnimating) {
      _demo.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _demo.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onReturn();
  }

  Future<void> _refresh() async {
    final s = await _service.status();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _onReturn() async {
    final waiting = _waiting;
    _waiting = false;
    await _refresh();
    if (!mounted || !waiting) return;
    if (_status!.canReadNotifications) {
      _say('presenceMessagesReady');
    } else if (_status!.restricted) {
      await _showRestrictedHelp();
    }
  }

  void _say(String key) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).translate(key))));

  Future<void> _toggleMessages(bool on) async {
    if (!on) {
      await _service.setMessages(false);
      await _refresh();
      return;
    }
    // Explication complète et accord explicite avant tout réglage système.
    final agreed = await showGlassSheet<bool>(context,
        builder: (_) => const _DisclosureSheet());
    if (agreed != true || !mounted) return;
    await NotificationService().requestPermission();
    await _service.setMessages(true);
    await _refresh();
    if (!mounted || _status!.canReadNotifications) return;
    _waiting = true;
    if (!await _service.openNotificationAccess()) {
      _waiting = false;
      if (mounted) _say('presenceUnavailable');
    }
  }

  Future<void> _toggleContacts(bool on) async {
    if (on) {
      final p = await PhoneContactsService().requestRead();
      if (!mounted) return;
      if (!PhoneContactsService.isGranted(p)) {
        _say('presenceContactsDenied');
        return;
      }
      // Les suggestions sont des notifications.
      await NotificationService().requestPermission();
    }
    await _service.setContacts(on);
    await _refresh();
  }

  Future<void> _showRestrictedHelp() => showGlassSheet<void>(context,
      builder: (_) => _RestrictedSheet(
            onAppInfo: () {
              _waiting = true;
              _service.openAppInfo();
            },
            onRetry: () {
              _waiting = true;
              _service.openNotificationAccess();
            },
          ));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final s = _status ?? const PresenceStatus();
    String tr(String k) => l10n.translate(k);

    return AppScaffold(
      title: Text(tr('presenceTitle')),
      body: ListView(
        padding: AppScaffold.pagePadding(context),
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: Space.l),
              child: FittedBox(child: PresenceDemo(t: _demo)),
            ),
          ),
          const SizedBox(height: Space.xl),
          Text(tr('presenceHeadline'),
              style: t.headlineMedium, textAlign: TextAlign.center),
          const SizedBox(height: Space.s),
          Text(tr('presenceIntro'),
              style: t.bodyLarge, textAlign: TextAlign.center),
          SectionHeader(tr('presenceSuggest')),
          Reveal(
            child: GlassCard(
              child: Column(children: [
                _Choice(
                  emoji: Emoji3D.bubble,
                  title: tr('presenceMessages'),
                  subtitle: tr(s.messages && !s.canReadNotifications
                      ? 'presenceMessagesBlocked'
                      : 'presenceMessagesHint'),
                  warning: s.messages && !s.canReadNotifications,
                  value: s.messages,
                  onChanged: _status == null ? null : _toggleMessages,
                ),
                if (s.messages && !s.canReadNotifications)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: s.restricted
                          ? _showRestrictedHelp
                          : () {
                              _waiting = true;
                              _service.openNotificationAccess();
                            },
                      child: Text(tr('presenceFinish')),
                    ),
                  ),
                const CardDivider(),
                _Choice(
                  emoji: Emoji3D.hug,
                  title: tr('presenceContacts'),
                  subtitle: tr('presenceContactsHint'),
                  value: s.contactsOn,
                  onChanged: _status == null ? null : _toggleContacts,
                ),
              ]),
            ),
          ),
          SectionHeader(tr('presenceShortcuts')),
          Reveal(
            index: 1,
            child: GlassCard(
              child: Column(children: [
                if (s.canPinWidget) ...[
                  _Shortcut(
                    emoji: Emoji3D.cake,
                    title: tr('presenceWidget'),
                    subtitle: tr('presenceWidgetHint'),
                    action: tr('presencePlace'),
                    onTap: () async {
                      if (!await _service.pinWidget() && mounted) {
                        _say('presenceUnavailable');
                      }
                    },
                  ),
                  const CardDivider(),
                ],
                if (s.canAddTile) ...[
                  _Shortcut(
                    emoji: Emoji3D.sparkles,
                    title: tr('presenceTile'),
                    subtitle: tr('presenceTileHint'),
                    action: tr('presencePlace'),
                    onTap: () async {
                      if (await _service.addTile() && mounted) {
                        _say('presenceTileDone');
                      }
                    },
                  ),
                  const CardDivider(),
                ],
                _Shortcut(
                  emoji: Emoji3D.letter,
                  title: tr('presenceSelect'),
                  subtitle: tr('presenceSelectHint'),
                ),
                const CardDivider(),
                _Shortcut(
                  emoji: Emoji3D.star,
                  title: tr('presenceIcon'),
                  subtitle: tr('presenceIconHint'),
                ),
              ]),
            ),
          ),
          const SizedBox(height: Space.l),
          NoticeCard(icon: Icons.lock_outline_rounded, text: tr('presencePrivacy')),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  final String emoji, title, subtitle;
  final bool value, warning;
  final ValueChanged<bool>? onChanged;
  const _Choice({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.warning = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SwitchListTile(
      contentPadding:
          const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.xs),
      secondary: Emoji3D(emoji, size: 42),
      title: Text(title),
      subtitle: Text(subtitle,
          style: warning ? TextStyle(color: c.error) : null),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _Shortcut extends StatelessWidget {
  final String emoji, title, subtitle;
  final String? action;
  final VoidCallback? onTap;
  const _Shortcut({
    required this.emoji,
    required this.title,
    required this.subtitle,
    this.action,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.xs),
        leading: Emoji3D(emoji, size: 42),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: action == null
            ? null
            : FilledButton.tonal(
                style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: Space.l)),
                onPressed: onTap,
                child: Text(action!)),
      );
}

/// Ce que B-Link lit, ce qu'elle garde, ce qu'elle n'envoie pas.
class _DisclosureSheet extends StatelessWidget {
  const _DisclosureSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    Widget line(IconData icon, String key) => Padding(
          padding: const EdgeInsets.only(bottom: Space.m),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(icon, size: 36),
            const SizedBox(width: Space.m),
            Expanded(child: Text(l10n.translate(key), style: t.bodyMedium)),
          ]),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          Space.page, Space.s, Space.page, Space.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: Emoji3D(Emoji3D.bubble, size: 84)),
          const SizedBox(height: Space.m),
          Text(l10n.translate('discloseTitle'),
              style: t.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: Space.l),
          line(Icons.notifications_active_outlined, 'discloseReads'),
          line(Icons.phonelink_lock_rounded, 'discloseLocal'),
          line(Icons.delete_sweep_outlined, 'discloseForget'),
          line(Icons.toggle_off_outlined, 'discloseStop'),
          const SizedBox(height: Space.s),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.translate('discloseAgree'))),
          const SizedBox(height: Space.s),
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.translate('discloseDecline'))),
        ],
      ),
    );
  }
}

/// Android 13+ grise l'interrupteur des apps installées par fichier APK :
/// le chemin à suivre, pas à pas.
class _RestrictedSheet extends StatelessWidget {
  final VoidCallback onAppInfo, onRetry;
  const _RestrictedSheet({required this.onAppInfo, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          Space.page, Space.s, Space.page, Space.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.translate('restrictedTitle'),
              style: t.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: Space.s),
          Text(l10n.translate('restrictedIntro'),
              style: t.bodyMedium, textAlign: TextAlign.center),
          const SizedBox(height: Space.l),
          for (final (i, key) in const [
            'restricted1', 'restricted2', 'restricted3' //
          ].indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.m),
              child: Row(children: [
                CircleAvatar(
                    radius: 16,
                    backgroundColor: c.secondary.withValues(alpha: 0.2),
                    child: Text('${i + 1}',
                        style: t.titleSmall?.copyWith(color: c.onSurface))),
                const SizedBox(width: Space.m),
                Expanded(child: Text(l10n.translate(key), style: t.bodyMedium)),
              ]),
            ),
          const SizedBox(height: Space.s),
          FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                onAppInfo();
              },
              child: Text(l10n.translate('restrictedOpen'))),
          const SizedBox(height: Space.s),
          TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                onRetry();
              },
              child: Text(l10n.translate('restrictedRetry'))),
        ],
      ),
    );
  }
}
