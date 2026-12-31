import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/app_localizations.dart';
import '../../models/user_profile.dart';
import '../../providers/profile_provider.dart';
import '../../screens/meetup_detail_screen.dart';
import '../../screens/meetup_form_screen.dart';
import '../../screens/meetups_screen.dart';
import '../../services/circle_service.dart';
import '../../services/meetup_service.dart';
import '../../services/safety_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/birth_circle.dart';
import '../../utils/birthday.dart';
import '../../utils/city.dart';
import '../../utils/meetup_idea.dart';
import '../profile_avatar.dart';
import '../ui/glass.dart';
import 'circle_orbit.dart';
import 'floating_emoji.dart';
import 'meetup_card.dart';

typedef _Offer = ({
  MeetupPlace place,
  List<CirclePerson> people,
  bool more,
  Meetup? existing,
});

/// À l'approche de son anniversaire : « 12 personnes fêtent le leur à
/// quelques jours du vôtre », avec une rencontre prête à lancer, ou celle
/// qui existe déjà et attend du monde. N'affiche rien s'il n'y a personne :
/// jamais de chiffre inventé.
class BirthdayMeetupCard extends StatefulWidget {
  final MeetupService? service;
  final CircleService? circle;
  final SafetyService? safety;
  const BirthdayMeetupCard({super.key, this.service, this.circle, this.safety});

  /// Jours avant l'anniversaire à partir desquels la carte apparaît.
  static const daysBefore = 21;

  @override
  State<BirthdayMeetupCard> createState() => _BirthdayMeetupCardState();
}

class _BirthdayMeetupCardState extends State<BirthdayMeetupCard> {
  Future<_Offer?>? _offer;
  String? _for;

  static String _hiddenKey(DateTime birthDate) =>
      'meetup_offer_hidden_${nextBirthday(birthDate, DateTime.now()).year}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final prov = context.watch<ProfileProvider>();
    final p = prov.profile;
    final ready = p != null &&
        canTakePart(prov) &&
        daysUntilBirthday(p.birthDate, DateTime.now()) <=
            BirthdayMeetupCard.daysBefore;
    final key = ready
        ? '${p.uid}|${p.birthDate}|${p.countryCode}|${p.birthCity}'
        : null;
    if (key == _for) return;
    _for = key;
    _offer = ready ? _find(p) : null;
  }

  Future<_Offer?> _find(UserProfile p) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_hiddenKey(p.birthDate)) ?? false) return null;
      final city = cityKey(p.countryCode, p.birthCity);
      final country =
          UserProfile.isValidCountryCode(p.countryCode) ? p.countryCode : null;
      final adult = isAdultProfile(p);
      final service = widget.service ?? MeetupService();
      final circle = widget.circle ?? CircleService();
      final blocked = await (widget.safety ?? SafetyService()).blockedUids();
      // Du plus proche au plus large, jusqu'à trouver du monde.
      for (final place in MeetupPlace.values) {
        final found = await service.upcoming(place,
            birthDayKey: UserProfile.dayKeyOf(p.birthDate),
            cityKey: city,
            countryCode: country);
        // Déjà organisateur : rien à proposer de plus.
        if (found.any((m) => m.creatorUid == p.uid)) return null;
        final open = [
          for (final m in found)
            if (!m.isFull &&
                !blocked.contains(m.creatorUid) &&
                (adult || !m.adultsOnly))
              m,
        ];
        final around = await circle.people(place,
            birthDate: p.birthDate, cityKey: city, countryCode: country);
        final near = [
          for (final c in around.people)
            if (c.closeness != Closeness.month) c,
        ];
        if (open.isNotEmpty || near.isNotEmpty) {
          return (
            place: place,
            people: near,
            more: near.length >= 50,
            existing: open.firstOrNull,
          );
        }
      }
    } catch (e) {
      debugPrint('Proposition de rencontre indisponible: $e');
    }
    return null;
  }

  Future<void> _hide(DateTime birthDate) async {
    setState(() => _offer = null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hiddenKey(birthDate), true);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<Object?>(builder: (_) => screen));
    final p = mounted ? context.read<ProfileProvider>().profile : null;
    if (p != null) setState(() => _offer = _find(p));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Offer?>(
        future: _offer,
        builder: (context, snap) {
          final o = _offer == null ? null : snap.data;
          final p = context.read<ProfileProvider>().profile;
          return AnimatedSize(
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: o == null || p == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: Space.m),
                    child: _card(context, o, p)),
          );
        },
      );

  Widget _card(BuildContext context, _Offer o, UserProfile p) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final online = o.place == MeetupPlace.online;
    final existing = o.existing;
    final idea = existing != null
        ? MeetupIdea.of(existing.theme)
        : MeetupIdea.suggestions(online: online, adult: isAdultProfile(p)).first;
    final n = o.people.length;
    final where = switch (o.place) {
      MeetupPlace.city => l10n
          .translate('inYourCity')
          .replaceAll('{city}', p.birthCity?.trim() ?? ''),
      MeetupPlace.country => l10n.translate('inYourCountry'),
      MeetupPlace.online => l10n.translate('inTheWorld'),
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.card),
      child: Stack(children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.95, -0.7),
                radius: 1.25,
                colors: [
                  Color.lerp(idea.top, idea.bottom, 0.3)!
                      .withValues(alpha: dark ? 0.5 : 0.85),
                  idea.bottom.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
        GlassCard(
          padding: const EdgeInsets.all(Space.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (n > 0) ...[
                        FaceStack(people: o.people),
                        const SizedBox(height: Space.m),
                      ],
                      Text(
                          existing != null
                              ? l10n.translate('offerExistingTitle')
                              : l10n.translate('offerTitle'),
                          style: t.titleLarge),
                      const SizedBox(height: Space.xs),
                      Text(
                          existing != null
                              ? '${existing.title}\n${shortMeetupDate(context, existing.startsAt)} · ${meetupWhere(l10n, existing)}'
                              : '${l10n.plural('offerCount', n, shown: o.more ? '$n+' : null)} $where.',
                          style: t.bodyMedium
                              ?.copyWith(color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
                const SizedBox(width: Space.s),
                FloatingEmoji(idea.emoji, size: 92),
              ]),
              const SizedBox(height: Space.l),
              Row(children: [
                Expanded(
                  flex: 3,
                  child: FilledButton(
                    onPressed: () => _open(existing != null
                        ? MeetupDetailScreen(
                            meetupId: existing.id, service: widget.service)
                        : MeetupFormScreen(
                            idea: idea,
                            online: online,
                            service: widget.service)),
                    child: Text(
                        l10n.translate(
                            existing != null ? 'offerSee' : 'offerLaunch'),
                        textAlign: TextAlign.center),
                  ),
                ),
                const SizedBox(width: Space.xs),
                Flexible(
                  flex: 2,
                  child: TextButton(
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4)),
                    onPressed: () => _hide(p.birthDate),
                    child: Text(l10n.translate('offerHide'),
                        textAlign: TextAlign.center),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Visages qui se chevauchent, déployés en éventail à l'arrivée.
class FaceStack extends StatelessWidget {
  final List<CirclePerson> people;
  const FaceStack({super.key, required this.people});

  static const _size = 40.0, _max = 4;

  @override
  Widget build(BuildContext context) {
    final shown = people.take(_max).toList();
    final still = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: Duration(milliseconds: still ? 0 : 900),
      curve: Curves.easeOutBack,
      builder: (_, v, _) => SizedBox(
        height: _size + 4,
        width: _size + 4 + (shown.length - 1) * 27.0,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, p) in shown.indexed)
              Positioned(
                left: i * 27.0 * v,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Glass.of(context).backdrop),
                  child: ProfileAvatar(
                      uid: p.uid,
                      name: p.name,
                      showPhoto: p.showPhoto,
                      avatar: p.avatar,
                      size: _size),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
