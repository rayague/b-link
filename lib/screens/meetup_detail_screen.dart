import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/user_profile.dart';
import '../providers/profile_provider.dart';
import '../services/meetup_service.dart';
import '../services/safety_service.dart';
import '../theme/app_theme.dart';
import '../utils/birth_circle.dart';
import '../utils/meetup_idea.dart';
import '../widgets/meetups/circle_orbit.dart';
import '../widgets/meetups/confetti_burst.dart';
import '../widgets/meetups/floating_emoji.dart';
import '../widgets/meetups/meetup_card.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/ui/components.dart';
import '../widgets/ui/glass.dart';
import '../widgets/ui/reveal.dart';
import 'meetups_screen.dart' show canTakePart, isAdultProfile;

typedef _Loaded = ({
  Meetup? meetup,
  MeetupAttendee? organizer,
  List<MeetupAttendee> attendees,
  bool attending,
  String? link,
});

/// Détail d'une rencontre : ambiance, compte à rebours, participants,
/// inscription et sécurité.
class MeetupDetailScreen extends StatefulWidget {
  final String meetupId;
  final MeetupService? service;

  /// Vient d'être créée : on fête ça.
  final bool celebrate;
  const MeetupDetailScreen(
      {super.key, required this.meetupId, this.service, this.celebrate = false});

  @override
  State<MeetupDetailScreen> createState() => _MeetupDetailScreenState();
}

class _MeetupDetailScreenState extends State<MeetupDetailScreen> {
  late final _service = widget.service ?? MeetupService();
  final _scroll = ScrollController();
  _Loaded? _data;
  bool _failed = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.celebrate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showConfetti(context);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final id = widget.meetupId;
      final meetup = await _service.get(id);
      final myUid = mounted ? context.read<ProfileProvider>().profile?.uid : null;
      if (meetup == null) {
        if (mounted) {
          setState(() => _data = (
                meetup: null,
                organizer: null,
                attendees: const [],
                attending: false,
                link: null
              ));
        }
        return;
      }
      final (attendees, attending, organizer) = await (
        _service.attendees(id),
        _service.isAttending(id),
        _service.face(meetup.creatorUid, meetup.creatorName),
      ).wait;
      final inside = attending || meetup.creatorUid == myUid;
      final link = meetup.online && inside && !meetup.cancelled
          ? await _service.callLink(id).catchError((_) => null)
          : null;
      if (!mounted) return;
      setState(() {
        _failed = false;
        _data = (
          meetup: meetup,
          organizer: organizer,
          attendees: attendees,
          attending: attending,
          link: link
        );
      });
    } catch (e) {
      debugPrint('❌ Rencontre illisible: $e');
      if (mounted) setState(() => _failed = _data == null);
    }
  }

  /// true si l'action a réussi.
  Future<bool> _run(Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    var ok = true;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      ok = false;
      debugPrint('❌ Rencontre: $e');
      messenger.showSnackBar(
          SnackBar(content: Text(l10n.translate('actionFailed'))));
    }
    await _load();
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  Future<void> _join(Meetup m, UserProfile me) async {
    if (!await showJoinSheet(context, m) || !mounted) return;
    final ok = await _run(
        () => _service.join(m.id, publicName: me.publicName ? me.name : null));
    if (ok && mounted) {
      HapticFeedback.mediumImpact();
      showConfetti(context);
    }
  }

  Future<void> _confirmCancel(Meetup meetup) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.translate('cancelMeetup')),
        content: Text(l10n.translate('cancelMeetupConfirm')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.translate('back'))),
          TextButton(
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.translate('cancelMeetup')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _run(() => _service.cancel(meetup.id));
  }

  /// Bouton principal, selon qui regarde.
  Widget? _action(Meetup m, _Loaded d, ProfileProvider prov) {
    final l10n = AppLocalizations.of(context);
    final me = prov.profile;
    if (m.cancelled || me == null) return null;
    final inside = d.attending || me.uid == m.creatorUid;
    if (inside) {
      final link = d.link;
      if (link == null) return null;
      return FilledButton.icon(
        onPressed: () =>
            launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
        icon: const Icon(Icons.videocam_rounded),
        label: Text(l10n.translate('openCall')),
      );
    }
    final (label, enabled) = switch (null) {
      _ when !canTakePart(prov) => ('completeMyProfile', true),
      _ when m.adultsOnly && !isAdultProfile(me) => ('adultsOnly', false),
      _ when m.isFull => ('meetupFull', false),
      _ => ('joinMeetup', true),
    };
    return FilledButton.icon(
      onPressed: _busy || !enabled
          ? null
          : () => canTakePart(prov)
              ? _join(m, me)
              : Navigator.of(context).pushNamed('/profile'),
      icon: const Icon(Icons.celebration_rounded),
      label: Text(l10n.translate(label)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prov = context.watch<ProfileProvider>();
    final d = _data, m = d?.meetup;
    return AppScaffold(
      title: Text(l10n.translate('meetupsButton')),
      bottomBar: m == null ? null : _action(m, d!, prov),
      body: d == null
          ? Center(
              child: _failed
                  ? LoadError(onRetry: () {
                      setState(() => _failed = false);
                      _load();
                    })
                  : const CircularProgressIndicator())
          : m == null
              ? Center(
                  child: EmptyState(
                      icon: Icons.event_busy_outlined,
                      title: l10n.translate('meetupGone')))
              : _page(context, m, d, prov),
    );
  }

  Widget _page(
      BuildContext context, Meetup m, _Loaded d, ProfileProvider prov) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final me = prov.profile;
    final idea = MeetupIdea.of(m.theme);
    final isCreator = me?.uid == m.creatorUid;
    final close = me == null
        ? null
        : BirthCircle.between(UserProfile.dayKeyOf(me.birthDate), m.birthDayKey);
    final faces = [
      if (d.organizer != null) (d.organizer!, true),
      for (final a in d.attendees) (a, false),
    ];
    final top = MediaQueryData.fromView(View.of(context)).padding.top;

    return ListView(
      controller: _scroll,
      padding: AppScaffold.pagePadding(context, top: 0, bottom: Space.xl)
          .copyWith(top: 0),
      children: [
        // Scène : elle s'éloigne plus lentement que la page.
        AnimatedBuilder(
          animation: _scroll,
          builder: (_, child) {
            final y = _scroll.hasClients ? _scroll.offset : 0.0;
            return Transform.translate(
              offset: Offset(0, y > 0 ? y * 0.35 : 0),
              child: Opacity(
                  opacity: (1 - y / 320).clamp(0.0, 1.0), child: child),
            );
          },
          child: SizedBox(
            height: top + kToolbarHeight + 190,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                Positioned(
                  left: -120,
                  right: -120,
                  top: -80,
                  bottom: -70,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(radius: 0.5, colors: [
                        Color.lerp(idea.top, idea.bottom, 0.35)!.withValues(
                            alpha: Theme.of(context).brightness ==
                                    Brightness.dark
                                ? 0.6
                                : 0.95),
                        idea.bottom.withValues(alpha: 0),
                      ]),
                    ),
                  ),
                ),
                Hero(
                    tag: 'meetup-${m.id}',
                    child: FloatingEmoji(idea.emoji, size: 164)),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.l),
        Text(m.title, textAlign: TextAlign.center, style: t.headlineMedium),
        const SizedBox(height: Space.m),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: Space.s,
          runSpacing: Space.s,
          children: [
            if (m.cancelled)
              MeetupTag(l10n.translate('meetupCancelled'), color: c.error)
            else
              MeetupTag(meetupCountdown(l10n, m.startsAt, DateTime.now()),
                  icon: Icons.schedule_rounded, color: c.secondary),
            if (close != null) ClosenessPill(close),
            MeetupTag(l10n.translate(m.adultsOnly ? 'adultsOnly' : 'openToAll'),
                color: c.onSurfaceVariant),
          ],
        ),
        if (d.attending || isCreator) ...[
          const SizedBox(height: Space.l),
          Reveal(
            child: NoticeCard(
                icon: Icons.check_circle_outline_rounded,
                tone: Tone.accent,
                text: l10n.translate(
                    isCreator ? 'youOrganize' : 'youAreComing')),
          ),
        ],
        const SizedBox(height: Space.l),
        Reveal(
          index: 1,
          child: GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow(
                    icon: Icons.event_outlined,
                    label: l10n.translate('meetupDateField'),
                    value: formatMeetupDate(context, m.startsAt)),
                const CardDivider(),
                InfoRow(
                    icon: m.online
                        ? Icons.videocam_outlined
                        : Icons.place_outlined,
                    label: l10n.translate(
                        m.online ? 'meetupOnline' : 'meetupPlaceField'),
                    value: m.online ? m.placeHint : meetupWhere(l10n, m)),
                if (m.online && d.link == null && !m.cancelled) ...[
                  const SizedBox(height: Space.xs),
                  Text(l10n.translate('callLinkAfterJoin'), style: t.bodySmall),
                ],
                if (m.description.isNotEmpty) ...[
                  const CardDivider(),
                  const SizedBox(height: Space.s),
                  Text(m.description, style: t.bodyLarge),
                ],
              ],
            ),
          ),
        ),
        SectionHeader(l10n.translate('meetupAttendees')),
        Reveal(
          index: 2,
          child: GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Space.m,
                  runSpacing: Space.m,
                  children: [
                    for (final (a, organizer) in faces)
                      _Guest(person: a, organizer: organizer),
                  ],
                ),
                const SizedBox(height: Space.l),
                SeatDots(
                    taken: m.attendeeCount,
                    total: m.maxAttendees,
                    size: 12,
                    color: CircleOrbit.colorOf(
                        context, close ?? Closeness.day)),
                const SizedBox(height: Space.s),
                Text(
                    m.isFull
                        ? l10n.translate('meetupFull')
                        : l10n.plural(
                            'seatsLeft', m.maxAttendees - m.attendeeCount),
                    style: t.bodyMedium),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.l),
        SafetyTipsCard(online: m.online),
        const SizedBox(height: Space.s),
        if (d.attending && !m.cancelled)
          TextButton.icon(
            onPressed: _busy ? null : () => _run(() => _service.leave(m.id)),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(l10n.translate('leaveMeetup')),
          ),
        if (isCreator && !m.cancelled)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: c.error),
            onPressed: _busy ? null : () => _confirmCancel(m),
            icon: const Icon(Icons.event_busy_outlined, size: 18),
            label: Text(l10n.translate('cancelMeetup')),
          ),
        if (!isCreator)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: c.onSurfaceVariant),
            onPressed: _busy
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final ok = await _run(() => SafetyService()
                        .report(m.creatorUid, 'inappropriate'));
                    if (ok) {
                      messenger.showSnackBar(SnackBar(
                          content: Text(l10n.translate('reportSent'))));
                    }
                  },
            icon: const Icon(Icons.flag_outlined, size: 18),
            label: Text(l10n.translate('reportOrganizer')),
          ),
      ],
    );
  }
}

class _Guest extends StatelessWidget {
  final MeetupAttendee person;
  final bool organizer;
  const _Guest({required this.person, required this.organizer});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final full = person.name?.trim() ?? '';
    final name = full.isEmpty
        ? l10n.translate('globeAnonymous')
        : full.split(RegExp(r'\s+')).first;
    return SizedBox(
      width: 72,
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
                width: 2, color: organizer ? c.secondary : Colors.transparent),
          ),
          child: ProfileAvatar(
              uid: person.uid,
              name: name,
              showPhoto: person.showPhoto,
              avatar: person.avatar,
              size: 52),
        ),
        const SizedBox(height: 4),
        Text(name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.labelMedium),
        if (organizer)
          Text(l10n.translate('organizerShort'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.labelSmall?.copyWith(color: c.secondary)),
      ]),
    );
  }
}
