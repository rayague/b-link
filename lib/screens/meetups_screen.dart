import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/user_profile.dart';
import '../providers/profile_provider.dart';
import '../services/circle_service.dart';
import '../services/meetup_service.dart';
import '../services/safety_service.dart';
import '../theme/app_theme.dart';
import '../utils/birth_circle.dart';
import '../utils/city.dart';
import '../utils/meetup_idea.dart';
import '../widgets/meetups/circle_orbit.dart';
import '../widgets/meetups/meetup_card.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/ui/components.dart';
import '../widgets/ui/glass.dart';
import '../widgets/ui/reveal.dart';
import 'meetup_detail_screen.dart';
import 'meetup_form_screen.dart';

export '../widgets/meetups/meetup_card.dart' show SafetyTipsCard;

/// Peut organiser / rejoindre : présent dans l'annuaire public (16+, non
/// masqué), comme l'exigent les règles Firestore.
bool canTakePart(ProfileProvider p) =>
    (p.profile?.shouldBePublished ?? false) && !p.hiddenByModeration;

bool isAdultProfile(UserProfile? p) =>
    p != null && UserProfile.ageOn(p.birthDate, DateTime.now()) >= 18;

/// Rencontres du cercle d'anniversaire : même jour, même semaine, même mois ;
/// dans sa ville, son pays ou en ligne. L'écran s'ouvre sur le lieu le plus
/// proche où il se passe quelque chose.
class MeetupsScreen extends StatefulWidget {
  static const routeName = '/meetups';

  /// Remplaçables dans les tests.
  final MeetupService? service;
  final CircleService? circle;
  final SafetyService? safety;
  const MeetupsScreen({super.key, this.service, this.circle, this.safety});

  @override
  State<MeetupsScreen> createState() => _MeetupsScreenState();
}

class _MeetupsScreenState extends State<MeetupsScreen> {
  late final _service = widget.service ?? MeetupService();
  late final _circle = widget.circle ?? CircleService();
  Future<Map<MeetupPlace, List<Meetup>>>? _future;
  final _people = <MeetupPlace, CirclePeople>{};
  final _asked = <MeetupPlace>{};

  /// null tant que l'on n'a pas choisi : le meilleur lieu est pris d'office.
  MeetupPlace? _chosen;
  Closeness? _focus;

  static String? _cityKey(UserProfile? p) =>
      cityKey(p?.countryCode, p?.birthCity);
  static String? _country(UserProfile? p) =>
      UserProfile.isValidCountryCode(p?.countryCode) ? p!.countryCode : null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<Map<MeetupPlace, List<Meetup>>> _load() async {
    final p = context.read<ProfileProvider>().profile;
    if (p == null) return const {};
    final adult = isAdultProfile(p);
    final blockedLater = (widget.safety ?? SafetyService()).blockedUids();
    final lists = await Future.wait([
      for (final place in MeetupPlace.values)
        _service.upcoming(place,
            birthDayKey: UserProfile.dayKeyOf(p.birthDate),
            cityKey: _cityKey(p),
            countryCode: _country(p)),
    ]);
    final blocked = await blockedLater;
    final result = {
      for (final (i, place) in MeetupPlace.values.indexed)
        place: [
          for (final m in lists[i])
            if (!blocked.contains(m.creatorUid) && (adult || !m.adultsOnly)) m,
        ],
    };
    if (mounted) _loadPeople(_chosen ?? _best(p, result));
    return result;
  }

  void _reload() => setState(() {
        _future = _load();
      });

  /// Le lieu le plus proche où une rencontre existe ; à défaut, le plus
  /// proche que l'on connaisse.
  static MeetupPlace _best(
      UserProfile? p, Map<MeetupPlace, List<Meetup>> found) {
    for (final place in MeetupPlace.values) {
      if (found[place]?.isNotEmpty ?? false) return place;
    }
    if (_cityKey(p) != null) return MeetupPlace.city;
    return _country(p) != null ? MeetupPlace.country : MeetupPlace.online;
  }

  Future<void> _loadPeople(MeetupPlace place) async {
    final p = context.read<ProfileProvider>().profile;
    if (p == null || !_asked.add(place)) return;
    try {
      final found = await _circle.people(place,
          birthDate: p.birthDate,
          cityKey: _cityKey(p),
          countryCode: _country(p));
      if (mounted) setState(() => _people[place] = found);
    } catch (e) {
      // Décor : sans réseau, l'anneau reste vide et l'écran fonctionne.
      _asked.remove(place);
      debugPrint('Cercle indisponible: $e');
    }
  }

  void _choose(MeetupPlace place) {
    HapticFeedback.selectionClick();
    setState(() {
      _chosen = place;
      _focus = null;
    });
    _loadPeople(place);
  }

  Future<void> _organize(MeetupPlace place, [MeetupIdea? idea]) async {
    final created = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => MeetupFormScreen(
            idea: idea,
            online: idea?.online ?? place == MeetupPlace.online,
            service: widget.service)));
    if (created == true && mounted) _reload();
  }

  Future<void> _openMeetup(Meetup m) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            MeetupDetailScreen(meetupId: m.id, service: widget.service)));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final profileProv = context.watch<ProfileProvider>();
    final me = profileProv.profile;
    final eligible = canTakePart(profileProv);
    final padding = AppScaffold.pagePadding(context, top: 0, bottom: 96);

    return FutureBuilder<Map<MeetupPlace, List<Meetup>>>(
      future: _future,
      builder: (context, snap) {
        final found = snap.data ?? const <MeetupPlace, List<Meetup>>{};
        final loading = snap.connectionState != ConnectionState.done;
        final place = _chosen ?? _best(me, found);
        final people = _people[place];
        return AppScaffold(
          title: Text(l10n.translate('meetupsTitle')),
          floatingActionButton: eligible
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.translate('organizeMeetup')),
                  onPressed: () => _organize(place),
                )
              : null,
          body: RefreshIndicator(
            edgeOffset: padding.top,
            onRefresh: () async {
              _asked.clear();
              _reload();
              await _future?.then((_) {}, onError: (_) {});
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: padding,
              children: [
                _Bleed(
                  child: CircleOrbit(
                    height: 256,
                    focus: _focus,
                    people: people?.people ?? const [],
                    me: _Me(profile: me),
                  ),
                ),
                _Headline(
                    place: place,
                    people: people,
                    city: me?.birthCity?.trim() ?? ''),
                const SizedBox(height: Space.m),
                _Rings(
                  people: people?.people ?? const [],
                  focus: _focus,
                  onFocus: (c) {
                    HapticFeedback.selectionClick();
                    setState(() => _focus = _focus == c ? null : c);
                  },
                ),
                const SizedBox(height: Space.l),
                _PlaceBar(
                  selected: place,
                  counts: {
                    for (final e in found.entries) e.key: e.value.length,
                  },
                  onSelect: _choose,
                ),
                const SizedBox(height: Space.l),
                if (!eligible) ...[
                  _ProfileHint(
                      icon: Icons.public_rounded,
                      text: l10n.translate('meetupsNeedPublic')),
                  const SizedBox(height: Space.s),
                ],
                ..._content(context, snap, loading, place, found, me, eligible),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _content(
      BuildContext context,
      AsyncSnapshot<Map<MeetupPlace, List<Meetup>>> snap,
      bool loading,
      MeetupPlace place,
      Map<MeetupPlace, List<Meetup>> found,
      UserProfile? me,
      bool eligible) {
    final l10n = AppLocalizations.of(context);
    if (loading && !snap.hasData) {
      return const [
        Padding(
          padding: EdgeInsets.all(Space.xxl),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (snap.hasError) {
      return [GlassCard(child: LoadError(onRetry: _reload))];
    }
    if (place == MeetupPlace.city && _cityKey(me) == null ||
        place == MeetupPlace.country && _country(me) == null) {
      return [
        _ProfileHint(
            icon: Icons.location_city_outlined,
            text: l10n.translate('meetupsSetPlace')),
      ];
    }
    final mine = me == null ? '' : UserProfile.dayKeyOf(me.birthDate);
    final all = [
      for (final m in found[place] ?? const <Meetup>[])
        (m, BirthCircle.between(mine, m.birthDayKey) ?? Closeness.month),
    ];
    final shown = [
      for (final e in all)
        if (_focus == null || e.$2 == _focus) e,
    ];
    final ideas = MeetupIdea.suggestions(
        online: place == MeetupPlace.online, adult: isAdultProfile(me));
    var i = 0;
    return [
      for (final c in Closeness.values)
        if (shown.any((e) => e.$2 == c)) ...[
          SectionHeader(l10n.translate('circleTitle_${c.name}')),
          for (final (m, _) in shown.where((e) => e.$2 == c)) ...[
            Reveal(
              key: ValueKey(m.id),
              index: i,
              child: MeetupCard(
                  meetup: m,
                  closeness: c,
                  phase: (i++) * 0.23,
                  onTap: () => _openMeetup(m)),
            ),
            const SizedBox(height: Space.m),
          ],
        ],
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: Space.s, bottom: Space.xs),
          child: Text(l10n.translate('noMeetups_${place.name}'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge),
        ),
      if (eligible) ...[
        SectionHeader(l10n.translate(
            shown.isEmpty ? 'meetupIdeasFirst' : 'meetupIdeasMore')),
        MeetupIdeas(ideas: ideas, onPick: (idea) => _organize(place, idea)),
      ],
    ];
  }
}

/// Va jusqu'aux bords de l'écran malgré la marge de la liste.
class _Bleed extends StatelessWidget {
  final Widget child;
  const _Bleed({required this.child});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return LayoutBuilder(
      builder: (_, box) => SizedBox(
        height: 256,
        child: OverflowBox(
            minWidth: width, maxWidth: width, child: child),
      ),
    );
  }
}

/// Soi, au centre du cercle.
class _Me extends StatelessWidget {
  final UserProfile? profile;
  const _Me({required this.profile});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Glass.of(context).backdrop,
        boxShadow: [
          BoxShadow(
              color: c.secondary.withValues(alpha: 0.45), blurRadius: 26),
        ],
      ),
      child: ProfileAvatar(
        uid: profile?.uid,
        name: profile?.name ?? '',
        showPhoto: profile?.hasPhoto ?? false,
        avatar: profile?.avatar,
        size: 78,
        animated: true,
      ),
    );
  }
}

/// « 38 personnes fêtent leur anniversaire autour du vôtre à Cotonou ».
class _Headline extends StatelessWidget {
  final MeetupPlace place;
  final CirclePeople? people;
  final String city;
  const _Headline(
      {required this.place, required this.people, required this.city});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final n = people?.people.length ?? 0;
    final where = switch (place) {
      MeetupPlace.city => l10n.translate('inYourCity').replaceAll('{city}',
          city.isEmpty ? l10n.translate('myCity').toLowerCase() : city),
      MeetupPlace.country => l10n.translate('inYourCountry'),
      MeetupPlace.online => l10n.translate('inTheWorld'),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: Column(
        key: ValueKey((place, n)),
        children: [
          if (n > 0) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CountUp(n, style: t.displaySmall),
                if (people!.more) Text('+', style: t.displaySmall),
              ],
            ),
            Text('${l10n.plural('circleCount', n)} $where',
                textAlign: TextAlign.center,
                style: t.bodyLarge?.copyWith(color: c.onSurfaceVariant)),
          ] else
            Text(l10n.translate('meetupsIntro'),
                textAlign: TextAlign.center,
                style: t.bodyLarge?.copyWith(color: c.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// Les trois anneaux, à toucher pour s'en approcher et filtrer la liste.
class _Rings extends StatelessWidget {
  final List<CirclePerson> people;
  final Closeness? focus;
  final void Function(Closeness) onFocus;
  const _Rings(
      {required this.people, required this.focus, required this.onFocus});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final c in Closeness.values)
          () {
            final color = CircleOrbit.colorOf(context, c);
            final on = focus == c;
            final n = people.where((p) => p.closeness == c).length;
            final label = l10n.translate('circle_${c.name}');
            return Semantics(
              button: true,
              selected: on,
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => onFocus(c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 9, vertical: Space.s),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: color.withValues(alpha: on ? 0.2 : 0.07),
                    border: Border.all(
                        color: color.withValues(alpha: on ? 0.9 : 0.25)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle, color: color)),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(n == 0 ? label : '$label · $n',
                          style: t.labelSmall?.copyWith(
                              color: color,
                              letterSpacing: 0,
                              fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

/// Ma ville / Mon pays / En ligne, avec une pastille qui glisse.
class _PlaceBar extends StatelessWidget {
  final MeetupPlace selected;
  final Map<MeetupPlace, int> counts;
  final void Function(MeetupPlace) onSelect;
  const _PlaceBar(
      {required this.selected, required this.counts, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    const icons = [
      Icons.location_city_rounded,
      Icons.flag_outlined,
      Icons.videocam_outlined,
    ];
    const keys = ['myCity', 'myCountry', 'meetupOnline'];
    return GlassCard(
      padding: const EdgeInsets.all(4),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutBack,
              alignment: Alignment(selected.index - 1.0, 0),
              child: FractionallySizedBox(
                widthFactor: 1 / 3,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(Radii.card - 5)),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (i, place) in MeetupPlace.values.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: place == selected,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.card - 5),
                      onTap: () => onSelect(place),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 9, horizontal: 4),
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 220),
                          style: t.labelMedium!.copyWith(
                              color: place == selected
                                  ? c.onPrimary
                                  : c.onSurfaceVariant,
                              fontWeight: FontWeight.w700),
                          child: Column(children: [
                            Icon(icons[i],
                                size: 20,
                                color: place == selected
                                    ? c.onPrimary
                                    : c.onSurfaceVariant),
                            const SizedBox(height: 3),
                            Text(
                                (counts[place] ?? 0) == 0
                                    ? l10n.translate(keys[i])
                                    : '${l10n.translate(keys[i])} · ${counts[place]}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ce qui manque au profil pour participer, avec le raccourci pour le régler.
class _ProfileHint extends StatelessWidget {
  final IconData icon;
  final String text;
  const _ProfileHint({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    return GlassCard(
      tint: c.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: c.primary, size: 20),
            const SizedBox(width: Space.m),
            Expanded(
                child:
                    Text(text, style: Theme.of(context).textTheme.bodyMedium)),
          ]),
          const SizedBox(height: Space.m),
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pushNamed('/profile'),
            child: Text(l10n.translate('completeMyProfile')),
          ),
        ],
      ),
    );
  }
}
