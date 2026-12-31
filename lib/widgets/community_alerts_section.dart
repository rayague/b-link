import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../providers/profile_provider.dart';
import '../services/community_alerts.dart';
import '../theme/app_theme.dart';
import '../utils/birth_circle.dart';
import '../utils/city.dart';
import 'meetups/circle_orbit.dart';
import 'ui/components.dart';

/// Notifications de la communauté : nouveaux jumeaux, et rencontres (de qui,
/// et où). Chaque réglage est lu en direct sur le compte.
class CommunityAlertsSection extends StatefulWidget {
  const CommunityAlertsSection({super.key, this.service});

  /// Remplaçable dans les tests.
  final CommunityAlertsService? service;

  @override
  State<CommunityAlertsSection> createState() => _CommunityAlertsSectionState();
}

class _CommunityAlertsSectionState extends State<CommunityAlertsSection> {
  late final _service = widget.service ?? CommunityAlertsService();
  late Stream<CommunityAlerts>? _stream = _watch();

  Stream<CommunityAlerts>? _watch() {
    try {
      return _service.watch();
    } catch (_) {
      return null; // Firebase indisponible.
    }
  }

  /// Le changement s'affiche aussitôt (copie locale) ; s'il est refusé, le
  /// flux remet l'ancien état et on le dit.
  void _save(Future<void> Function() write) {
    HapticFeedback.selectionClick();
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    write().catchError((Object e) {
      debugPrint('❌ Réglage de notification: $e');
      messenger.showSnackBar(
          SnackBar(content: Text(l10n.translate('actionFailed'))));
    });
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<CommunityAlerts>(
        stream: _stream,
        builder: (context, snap) => _content(context, snap.data, snap.hasError),
      );

  /// [a] null : état inconnu. Les réglages sont alors inactifs, plutôt que
  /// d'afficher un choix qui n'est peut-être pas le bon.
  Widget _content(BuildContext context, CommunityAlerts? a, bool failed) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final still = MediaQuery.of(context).disableAnimations;
    final open = a?.meetups ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (a == null && (failed || _stream == null)) ...[
          NoticeCard(
              icon: Icons.cloud_off_rounded,
              text: l10n.translate(
                  _stream == null ? 'alertsSignedOut' : 'alertsUnavailable')),
          if (failed)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: () => setState(() => _stream = _watch()),
                  child: Text(l10n.translate('retry'))),
            ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.group_add_outlined),
          title: Text(l10n.translate('newTwinsSetting')),
          subtitle: Text(l10n.translate('newTwinsSettingDesc')),
          value: a?.newTwins ?? false,
          onChanged: a == null
              ? null
              : (v) => _save(() => _service.setNewTwins(v)),
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.celebration_outlined),
          title: Text(l10n.translate('meetupsSetting')),
          subtitle: Text(l10n.translate('meetupsSettingDesc')),
          value: open,
          onChanged: a == null
              ? null
              : (v) => _save(() => _service.setMeetups(v)),
        ),
        AnimatedSize(
          duration: Duration(milliseconds: still ? 1 : 340),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !open
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(t, l10n.translate('alertsWho')),
                    _chips(context, a!, MeetupAlert.who),
                    _label(t, l10n.translate('alertsWhere')),
                    _chips(context, a, MeetupAlert.where),
                    const SizedBox(height: Space.m),
                    AnimatedSwitcher(
                      duration: Duration(milliseconds: still ? 0 : 260),
                      child: Text(_summary(l10n, a),
                          key: ValueKey(_summary(l10n, a)),
                          style: t.bodySmall),
                    ),
                    ..._obstacle(context, a),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _label(TextTheme t, String text) => Padding(
        padding: const EdgeInsets.only(top: Space.m, bottom: Space.s),
        child: Text(text, style: t.bodySmall),
      );

  Widget _chips(
      BuildContext context, CommunityAlerts a, List<MeetupAlert> group) {
    final l10n = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    return Wrap(
      spacing: Space.s,
      runSpacing: 0, // la zone d'appui des puces suffit
      children: [
        for (final alert in group)
          FilterChip(
            avatar: switch (alert) {
              MeetupAlert.city =>
                Icon(Icons.location_city_rounded, size: 18, color: c.primary),
              MeetupAlert.online =>
                Icon(Icons.videocam_outlined, size: 18, color: c.primary),
              // Les couleurs des anneaux de l'écran des rencontres.
              _ => Center(
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: CircleOrbit.colorOf(
                            context, Closeness.values[alert.index])),
                  ),
                ),
            },
            label: Text(l10n.translate('alert_${alert.name}')),
            selected: a.wants(alert),
            onSelected: (on) => _save(() => _service.setAlert(alert, on, a)),
          ),
      ],
    );
  }

  /// La phrase qui dit exactement ce qui arrivera.
  static String _summary(AppLocalizations l10n, CommunityAlerts a) {
    String join(List<MeetupAlert> group) {
      final words = [
        for (final o in group)
          if (a.wants(o)) l10n.translate('alertWord_${o.name}'),
      ];
      if (words.length < 2) return words.join();
      return '${words.take(words.length - 1).join(', ')} '
          '${l10n.translate('orWord')} ${words.last}';
    }

    return l10n
        .translate('alertsSummary')
        .replaceAll('{who}', join(MeetupAlert.who))
        .replaceAll('{where}', join(MeetupAlert.where));
  }

  /// Ce qui, dans le profil, empêche ces notifications d'arriver.
  List<Widget> _obstacle(BuildContext context, CommunityAlerts a) {
    final l10n = AppLocalizations.of(context);
    final p = context.watch<ProfileProvider>().profile;
    if (p == null) return const [];
    final cityHidden = a.wants(MeetupAlert.city) &&
        (!p.publicBirthCity || cityKey(p.countryCode, p.birthCity) == null);
    final key = !p.shouldBePublished
        ? 'alertsNeedPublic'
        : cityHidden
            ? 'alertsNeedCity'
            : null;
    if (key == null) return const [];
    return [
      const SizedBox(height: Space.m),
      NoticeCard(
          icon: Icons.info_outline_rounded,
          tone: Tone.danger,
          text: l10n.translate(key)),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => Navigator.of(context).pushNamed('/profile'),
          child: Text(l10n.translate('completeMyProfile')),
        ),
      ),
    ];
  }
}
