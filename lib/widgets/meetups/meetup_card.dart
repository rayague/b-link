import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../services/meetup_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/birth_circle.dart';
import '../../utils/meetup_idea.dart';
import '../ui/components.dart';
import '../ui/glass.dart';
import 'circle_orbit.dart';
import 'floating_emoji.dart';

String formatMeetupDate(BuildContext context, DateTime at) {
  final locale = AppLocalizations.of(context).locale.languageCode;
  return DateFormat.yMMMMEEEEd(locale).add_jm().format(at);
}

/// Date courte des cartes : « sam. 3 janv. · 19:00 ».
String shortMeetupDate(BuildContext context, DateTime at) {
  final locale = AppLocalizations.of(context).locale.languageCode;
  return '${DateFormat.MMMEd(locale).format(at)} · ${DateFormat.jm(locale).format(at)}';
}

/// « Aujourd'hui », « Demain », « Dans 5 jours ».
String meetupCountdown(AppLocalizations l10n, DateTime at, DateTime now) {
  final days = DateTime.utc(at.year, at.month, at.day)
      .difference(DateTime.utc(now.year, now.month, now.day))
      .inDays;
  return switch (days) {
    <= 0 => l10n.translate('todayShort'),
    1 => l10n.translate('tomorrow'),
    _ => l10n.translate('inDaysPlural').replaceAll('{count}', '$days'),
  };
}

/// Où : le lieu et sa ville, ou le service d'appel.
String meetupWhere(AppLocalizations l10n, Meetup m) {
  if (m.online) return '${l10n.translate('meetupOnline')} · ${m.placeHint}';
  final city = m.cityName?.trim() ?? '';
  return city.isEmpty || m.placeHint.toLowerCase().contains(city.toLowerCase())
      ? m.placeHint
      : '${m.placeHint} · $city';
}

/// Étiquette colorée d'un anneau du cercle.
class ClosenessPill extends StatelessWidget {
  final Closeness closeness;
  const ClosenessPill(this.closeness, {super.key});

  @override
  Widget build(BuildContext context) => MeetupTag(
        AppLocalizations.of(context).translate('circle_${closeness.name}'),
        color: CircleOrbit.colorOf(context, closeness),
      );
}

class MeetupTag extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const MeetupTag(this.label, {super.key, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: color, fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}

/// Places d'une rencontre, une pastille chacune ; elles se remplissent l'une
/// après l'autre.
class SeatDots extends StatelessWidget {
  final int taken, total;
  final Color color;
  final double size;
  const SeatDots(
      {super.key,
      required this.taken,
      required this.total,
      required this.color,
      this.size = 9});

  @override
  Widget build(BuildContext context) {
    final off = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.13);
    final still = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? taken.toDouble() : 0, end: taken.toDouble()),
      duration: Duration(milliseconds: still ? 0 : 420 + taken * 70),
      curve: Curves.easeOut,
      builder: (_, v, _) => Wrap(
        spacing: size * 0.45,
        runSpacing: size * 0.45,
        children: [
          for (var i = 0; i < total; i++)
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.lerp(off, color, (v - i).clamp(0.0, 1.0)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Carte d'une rencontre : l'ambiance en 3D, quand, où, et combien de places
/// il reste. Sert aussi d'aperçu dans le formulaire ([preview]).
class MeetupCard extends StatelessWidget {
  final Meetup meetup;
  final Closeness? closeness;
  final VoidCallback? onTap;
  final bool preview;
  final double phase;
  const MeetupCard({
    super.key,
    required this.meetup,
    this.closeness,
    this.onTap,
    this.preview = false,
    this.phase = 0,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final m = meetup;
    final idea = MeetupIdea.of(m.theme);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final free = (m.maxAttendees - m.attendeeCount).clamp(0, m.maxAttendees);
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(children: [
            Icon(icon, size: 15, color: c.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        t.bodyMedium?.copyWith(color: c.onSurfaceVariant))),
          ]),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.card),
      child: Stack(
        children: [
          // Lumière de l'ambiance, derrière le verre.
          Positioned(
            right: -46,
            top: -30,
            bottom: -30,
            width: 210,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 450),
              decoration: BoxDecoration(
                gradient: RadialGradient(colors: [
                  Color.lerp(idea.top, idea.bottom, 0.3)!
                      .withValues(alpha: dark ? 0.55 : 0.85),
                  idea.bottom.withValues(alpha: 0),
                ]),
              ),
            ),
          ),
          GlassCard(
            onTap: onTap,
            padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.s, Space.l),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        if (closeness != null) ClosenessPill(closeness!),
                        if (m.online)
                          MeetupTag(l10n.translate('meetupOnline'),
                              icon: Icons.videocam_rounded, color: c.primary),
                        if (m.adultsOnly)
                          MeetupTag(l10n.translate('adultsOnlyShort'),
                              color: c.onSurfaceVariant),
                      ]),
                      const SizedBox(height: Space.s),
                      Text(m.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.titleMedium),
                      line(Icons.event_rounded,
                          shortMeetupDate(context, m.startsAt)),
                      line(
                          m.online
                              ? Icons.public_rounded
                              : Icons.place_outlined,
                          meetupWhere(l10n, m)),
                      const SizedBox(height: Space.m),
                      if (m.maxAttendees <= 20)
                        SeatDots(
                            taken: m.attendeeCount,
                            total: m.maxAttendees,
                            color: Color.lerp(idea.bottom,
                                dark ? Colors.white : Colors.black, 0.12)!),
                      const SizedBox(height: 6),
                      Text(
                          m.isFull
                              ? l10n.translate('meetupFull')
                              : l10n.plural('seatsLeft', free),
                          style: t.labelMedium),
                    ],
                  ),
                ),
                const SizedBox(width: Space.xs),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 420),
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (child, a) => ScaleTransition(
                      scale: a, child: FadeTransition(opacity: a, child: child)),
                  child: preview
                      ? FloatingEmoji(idea.emoji,
                          key: ValueKey(idea.id), size: 88)
                      : Hero(
                          tag: 'meetup-${m.id}',
                          child: FloatingEmoji(idea.emoji,
                              size: 88, phase: phase),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Carrousel d'idées prêtes à l'emploi : toucher l'une d'elles ouvre le
/// formulaire déjà rempli. Les cartes pivotent en glissant.
class MeetupIdeas extends StatefulWidget {
  final List<MeetupIdea> ideas;
  final void Function(MeetupIdea) onPick;
  const MeetupIdeas({super.key, required this.ideas, required this.onPick});

  @override
  State<MeetupIdeas> createState() => _MeetupIdeasState();
}

class _MeetupIdeasState extends State<MeetupIdeas> {
  static const _width = 148.0, _gap = Space.m;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    // Hauteur du texte suivie : les grandes polices ne débordent pas.
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return SizedBox(
      height: 112 + 74 * scale,
      child: ListView.builder(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: widget.ideas.length,
        itemBuilder: (context, i) {
          final idea = widget.ideas[i];
          return AnimatedBuilder(
            animation: _scroll,
            builder: (_, child) {
              final offset = _scroll.hasClients ? _scroll.offset : 0.0;
              final view = _scroll.hasClients
                  ? _scroll.position.viewportDimension
                  : 360.0;
              final x = (i * (_width + _gap) - offset + _width / 2 - view / 2) /
                  view;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateY((-x * 0.42).clamp(-0.5, 0.5)),
                child: child,
              );
            },
            child: Padding(
              padding: EdgeInsets.only(
                  right: i == widget.ideas.length - 1 ? 0 : _gap),
              child: SizedBox(
                width: _width,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Radii.card),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [idea.top, Color.lerp(idea.top, idea.bottom, 0.75)!],
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.card),
                      onTap: () => widget.onPick(idea),
                      child: Padding(
                        padding: const EdgeInsets.all(Space.m),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Align(
                                alignment: Alignment.centerRight,
                                child: FloatingEmoji(idea.emoji,
                                    size: 72, phase: i * 0.21)),
                            const Spacer(),
                            // Encre sombre : les cartes restent claires dans
                            // les deux thèmes.
                            Text(l10n.translate('idea_${idea.id}'),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: t.titleSmall
                                    ?.copyWith(color: Brand.ink, height: 1.2)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Conseils affichés sur chaque rencontre : rencontrer des inconnus.
class SafetyTipsCard extends StatelessWidget {
  final bool online;
  const SafetyTipsCard({super.key, this.online = false});

  static List<String> tips(bool online) => online
      ? const ['safetyOnlineInfo', 'safetyOnlineLeave', 'safetyReport']
      : const [
          'safetyPublicPlace',
          'safetyTellSomeone',
          'safetyNoAddress',
          'safetyReport',
        ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return GlassCard(
      tint: c.secondary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.shield_outlined, color: c.secondary, size: 20),
            const SizedBox(width: Space.s),
            Expanded(
                child: Text(
                    l10n.translate(online ? 'safetyTitleOnline' : 'safetyTitle'),
                    style: t.titleSmall)),
          ]),
          const SizedBox(height: Space.s),
          for (final key in tips(online))
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('·  ', style: t.bodyMedium),
                  Expanded(child: Text(l10n.translate(key), style: t.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Rappel de sécurité avant chaque inscription. Renvoie true si la personne
/// confirme.
Future<bool> showJoinSheet(BuildContext context, Meetup m) async {
  final ok = await showGlassSheet<bool>(context, builder: (sheet) {
    final l10n = AppLocalizations.of(sheet);
    final t = Theme.of(sheet).textTheme;
    final c = Theme.of(sheet).colorScheme;
    const icons = {
      'safetyPublicPlace': Icons.storefront_outlined,
      'safetyTellSomeone': Icons.favorite_border_rounded,
      'safetyNoAddress': Icons.home_outlined,
      'safetyReport': Icons.flag_outlined,
      'safetyOnlineInfo': Icons.lock_outline_rounded,
      'safetyOnlineLeave': Icons.logout_rounded,
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          Space.page, Space.s, Space.page, Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: FloatingEmoji(MeetupIdea.of(m.theme).emoji, size: 84)),
          const SizedBox(height: Space.m),
          Text(l10n.translate('joinSheetTitle'),
              textAlign: TextAlign.center, style: t.headlineSmall),
          const SizedBox(height: Space.xs),
          Text(l10n.translate('joinSheetBody'),
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: Space.l),
          for (final key in SafetyTipsCard.tips(m.online))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                IconBadge(icons[key]!, tone: Tone.accent, size: 36),
                const SizedBox(width: Space.m),
                Expanded(child: Text(l10n.translate(key), style: t.bodyMedium)),
              ]),
            ),
          const SizedBox(height: Space.l),
          FilledButton.icon(
            onPressed: () => Navigator.pop(sheet, true),
            icon: const Icon(Icons.celebration_rounded),
            label: Text(l10n.translate('joinConfirm')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(sheet, false),
            child: Text(l10n.translate('notNow')),
          ),
        ],
      ),
    );
  });
  return ok == true;
}
