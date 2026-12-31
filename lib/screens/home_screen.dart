import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/contact.dart';
import '../providers/contact_provider.dart';
import '../providers/profile_provider.dart';
import '../services/analytics_service.dart';
import '../theme/app_theme.dart';
import '../utils/birthday.dart';
import '../utils/birthday_labels.dart';
import '../utils/relations.dart';
import '../widgets/contact_avatar.dart';
import '../widgets/countdown_ring.dart';
import '../widgets/meetups/birthday_meetup_card.dart';
import '../widgets/message_sheet.dart';
import '../widgets/offline_banner.dart';
import '../widgets/today_twins_section.dart';
import '../widgets/ui/components.dart';
import '../widgets/ui/glass.dart';
import '../widgets/ui/reveal.dart';
import 'celebration_screen.dart';
import 'contact_detail_screen.dart' show WishedChip;
import 'settings_screen.dart';
import 'surprise_screen.dart';

/// Accueil : l'anniversaire du jour (ou le prochain), les suivants, et
/// l'accès aux autres espaces.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Fenêtre des anniversaires listés sur l'accueil.
  static const _horizonDays = 60;

  /// « Il n'est pas trop tard » : oublis des derniers jours.
  static const _belatedDays = 3;

  @override
  void initState() {
    super.initState();
    AnalyticsService().logScreenView(screenName: 'HomeScreen');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final contacts = context.watch<ContactProvider>();
    final profile = context.watch<ProfileProvider>().profile;
    final now = DateTime.now();

    final upcoming = [
      for (final contact in contacts.upcoming(366, now: now))
        (contact, daysUntilBirthday(parseBirthDate(contact.date)!, now)),
    ];
    final today = [
      for (final u in upcoming)
        if (u.$2 == 0) u.$1,
    ];
    // Le prochain, même s'il est dans plusieurs mois : l'accueil n'annonce
    // « aucun anniversaire » que si l'on n'a noté personne.
    final later = [
      for (final u in upcoming)
        if (u.$2 > 0) u,
    ];
    final belated = contacts.belated(_belatedDays, now: now);
    // Le premier à venir est déjà sur la carte principale s'il n'y a pas
    // d'anniversaire aujourd'hui.
    final listed = later
        .skip(today.isEmpty ? 1 : 0)
        .where((u) => u.$2 <= _horizonDays)
        .take(5)
        .toList();
    final firstName = profile?.givenName?.trim().isNotEmpty == true
        ? profile!.givenName!.trim()
        : (profile?.name.trim().split(RegExp(r'\s+')).first ?? '');

    return AppScaffold(
      actions: [
        IconButton(
          tooltip: l10n.translate('myProfile'),
          icon: const Icon(Icons.person_outline_rounded),
          onPressed: () => Navigator.of(context).pushNamed('/profile'),
        ),
        IconButton(
          tooltip: l10n.translate('settings'),
          icon: const Icon(Icons.settings_outlined),
          onPressed: () =>
              Navigator.of(context).pushNamed(SettingsScreen.routeName),
        ),
      ],
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              edgeOffset: AppScaffold.pagePadding(context).top,
              onRefresh: () =>
                  contacts.loadContacts(locale: l10n.locale.languageCode),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: AppScaffold.pagePadding(context, top: Space.l),
                children: [
                  Text(
                    DateFormat.MMMMEEEEd(
                      l10n.locale.languageCode,
                    ).format(now).toUpperCase(),
                    style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    firstName.isEmpty
                        ? l10n.translate('helloNoName')
                        : l10n
                              .translate('hello')
                              .replaceAll('{name}', firstName),
                    style: t.headlineMedium,
                  ),
                  const SizedBox(height: Space.xl),
                  if (profile != null &&
                      daysUntilBirthday(profile.birthDate, now) == 0) ...[
                    Reveal(child: _MyBirthdayCard(firstName: firstName)),
                    const SizedBox(height: Space.m),
                  ],
                  Reveal(
                    child: _HeroCard(
                      today: today,
                      next: later.isEmpty ? null : later.first,
                    ),
                  ),
                  if (belated.isNotEmpty) ...[
                    const SizedBox(height: Space.m),
                    Reveal(index: 1, child: _BelatedCard(belated: belated)),
                  ],
                  const SizedBox(height: Space.m),
                  Reveal(
                    index: 1,
                    child: _StatsRow(contacts: contacts.contacts, now: now),
                  ),
                  // À l'approche de son propre anniversaire.
                  const BirthdayMeetupCard(),
                  // Rechargé quand le jour change.
                  TodayTwinsSection(key: ValueKey(DateUtils.dateOnly(now))),
                  if (listed.isNotEmpty) ...[
                    SectionHeader(
                      l10n.translate('upcomingTitle'),
                      actionLabel: l10n.translate('viewAll'),
                      onAction: () => Navigator.of(context).pushNamed('/list'),
                    ),
                    Reveal(
                      index: 2,
                      child: GlassCard(
                        padding: const EdgeInsets.symmetric(vertical: Space.xs),
                        child: Column(
                          children: [
                            for (final (i, (contact, days))
                                in listed.indexed) ...[
                              if (i > 0) const Divider(indent: 72),
                              _UpcomingTile(contact: contact, days: days),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                  SectionHeader(l10n.translate('exploreTitle')),
                  const Reveal(index: 3, child: _ExploreGrid()),
                ],
              ),
            ),
          ),
          const OfflineBanner(),
        ],
      ),
    );
  }
}

/// Le jour de son propre anniversaire : souffler ses bougies, puis lire ses
/// vœux.
class _MyBirthdayCard extends StatelessWidget {
  final String firstName;
  const _MyBirthdayCard({required this.firstName});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return GlassCard(
      tint: c.secondary,
      padding: const EdgeInsets.all(Space.xl),
      onTap: () => Navigator.of(context).push(
        CelebrationScreen.route(
          CelebrationScreen(
            name: firstName,
            actionLabel: l10n.translate('seeYourWishes'),
            onAction: () =>
                Navigator.of(context).pushReplacementNamed('/wishes'),
          ),
        ),
      ),
      child: Row(
        children: [
          const IconBadge(Icons.cake_outlined, tone: Tone.accent, size: 48),
          const SizedBox(width: Space.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n
                      .translate('happyBirthdayName')
                      .replaceAll('{name}', firstName),
                  style: t.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.translate('blowYourCandles'),
                  style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// Carte principale : les anniversaires du jour, sinon le prochain.
class _HeroCard extends StatelessWidget {
  final List<Contact> today;
  final (Contact, int)? next;
  const _HeroCard({required this.today, required this.next});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;

    if (today.isNotEmpty) {
      return GlassCard(
        tint: c.secondary,
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Pill(
              l10n.translate('todayShort'),
              tone: Tone.accent,
              icon: Icons.cake_outlined,
              strong: true,
            ),
            for (final (i, contact) in today.indexed) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.only(top: Space.l),
                  child: Divider(),
                ),
              const SizedBox(height: Space.l),
              _TodayPerson(contact: contact),
            ],
          ],
        ),
      );
    }

    final n = next;
    if (n == null) {
      return GlassCard(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const IconBadge(Icons.event_available_outlined),
            const SizedBox(height: Space.l),
            Text(l10n.translate('noUpcomingBirthdays'), style: t.titleMedium),
            const SizedBox(height: Space.xs),
            Text(
              l10n.translate('noUpcomingHint'),
              style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: Space.l),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pushNamed('/import'),
              icon: const Icon(Icons.contacts_outlined),
              label: Text(l10n.translate('importContacts')),
            ),
            const SizedBox(height: Space.s),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pushNamed('/list'),
              icon: const Icon(Icons.person_add_alt_rounded),
              label: Text(l10n.translate('addContactAction')),
            ),
          ],
        ),
      );
    }

    final (contact, days) = n;
    final birth = parseBirthDate(contact.date)!;
    final age = ageAtNextBirthday(birth, DateTime.now());
    return GlassCard(
      padding: const EdgeInsets.all(Space.xl),
      onTap: () =>
          Navigator.of(context).pushNamed('/detail', arguments: contact),
      child: Row(
        children: [
          CountdownRing(
            days: days,
            size: 124,
            child: Hero(
              tag: 'contact-${contact.id}',
              child: ContactAvatar(
                name: contact.name,
                imagePath: contact.imageUri,
                size: 76,
              ),
            ),
          ),
          const SizedBox(width: Space.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.translate('nextBirthday').toUpperCase(),
                  style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                ),
                const SizedBox(height: Space.xs),
                Text(
                  contact.name,
                  style: t.titleLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    dayMonthLabel(l10n, birth),
                    if (age != null)
                      l10n.translate('turnsAge').replaceAll('{age}', '$age'),
                  ].join(' · '),
                  style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                ),
                const SizedBox(height: Space.xs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: DaysLeft(
                    days: days,
                    label: l10n.translate(days == 1 ? 'dayLeft' : 'daysLeft'),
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

/// Une personne fêtée aujourd'hui : son âge, écrire, offrir une surprise,
/// et si c'est déjà fait.
class _TodayPerson extends StatelessWidget {
  final Contact contact;
  const _TodayPerson({required this.contact});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final birth = parseBirthDate(contact.date);
    final age = birth == null ? null : ageAtNextBirthday(birth, DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(Radii.control),
          onTap: () =>
              Navigator.of(context).pushNamed('/detail', arguments: contact),
          child: Row(
            children: [
              Hero(
                tag: 'contact-${contact.id}',
                child: ContactAvatar(
                  name: contact.name,
                  imagePath: contact.imageUri,
                  size: 56,
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(contact.name, style: t.titleLarge),
                    Text(
                      age != null
                          ? l10n
                                .translate('turnsAgeToday')
                                .replaceAll('{age}', '$age')
                          : l10n.translate('birthdayToday'),
                      style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.m),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => SurpriseScreen(contact: contact)),
          ),
          icon: const Icon(Icons.redeem_outlined, size: 20),
          label: Text(l10n.translate('sendSurprise')),
        ),
        const SizedBox(height: Space.s),
        OutlinedButton.icon(
          onPressed: () => showBirthdayMessageSheet(
            context,
            name: contact.name,
            relation: contact.relation,
            phone: contact.phone,
            contact: contact,
          ),
          icon: const Icon(Icons.edit_note_rounded),
          label: Text(l10n.translate('writeMessage')),
        ),
        if (contact.id != null) ...[
          const SizedBox(height: Space.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: WishedChip(contact: contact),
          ),
        ],
      ],
    );
  }
}

/// Anniversaires des derniers jours, pas encore souhaités.
class _BelatedCard extends StatelessWidget {
  final List<(Contact, int)> belated;
  const _BelatedCard({required this.belated});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: Space.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.l),
            child: Text(l10n.translate('notTooLate'), style: t.titleSmall),
          ),
          for (final (contact, days) in belated)
            ListTile(
              leading: ContactAvatar(
                name: contact.name,
                imagePath: contact.imageUri,
              ),
              title: Text(
                contact.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                days == 1
                    ? l10n.translate('itWasYesterday')
                    : l10n
                          .translate('itWasDaysAgo')
                          .replaceAll('{count}', '$days'),
              ),
              onTap: () => showBirthdayMessageSheet(
                context,
                name: contact.name,
                relation: contact.relation,
                phone: contact.phone,
                contact: contact,
              ),
              trailing: IconButton(
                tooltip: l10n.translate('markWished'),
                icon: const Icon(Icons.check_rounded),
                onPressed: () => context.read<ContactProvider>().setWished(
                  contact.id!,
                  true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Trois chiffres utiles : contacts, anniversaires cette semaine, ce mois.
class _StatsRow extends StatelessWidget {
  final List<Contact> contacts;
  final DateTime now;
  const _StatsRow({required this.contacts, required this.now});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    var week = 0, month = 0;
    for (final c in contacts) {
      final birth = parseBirthDate(c.date);
      if (birth == null) continue;
      if (daysUntilBirthday(birth, now) < 7) week++;
      if (birth.month == now.month) month++;
    }
    Widget stat(int value, String label) => Expanded(
      child: GlassCard(
        onTap: () => Navigator.of(context).pushNamed('/list'),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.l,
          vertical: Space.m,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CountUp(value, style: Theme.of(context).textTheme.titleLarge),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        stat(contacts.length, l10n.translate('statContacts')),
        const SizedBox(width: Space.s),
        stat(week, l10n.translate('statThisWeek')),
        const SizedBox(width: Space.s),
        stat(month, l10n.translate('statThisMonth')),
      ],
    );
  }
}

class _UpcomingTile extends StatelessWidget {
  final Contact contact;
  final int days;
  const _UpcomingTile({required this.contact, required this.days});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final birth = parseBirthDate(contact.date)!;
    return ListTile(
      onTap: () =>
          Navigator.of(context).pushNamed('/detail', arguments: contact),
      leading: ContactAvatar(name: contact.name, imagePath: contact.imageUri),
      title: Text(contact.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${relationLabel(l10n, contact.relation)} · ${dayMonthLabel(l10n, birth)}',
      ),
      trailing: Pill(
        countdownLabel(l10n, days),
        tone: days <= 7 ? Tone.primary : Tone.neutral,
      ),
    );
  }
}

class _ExploreGrid extends StatelessWidget {
  const _ExploreGrid();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    Widget tile(
      IconData icon,
      String title,
      String subtitle,
      String route, {
      Tone tone = Tone.primary,
    }) => GlassCard(
      onTap: () => Navigator.of(context).pushNamed(route),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon, tone: tone),
          const SizedBox(height: Space.m),
          Text(title, style: t.titleSmall),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: t.bodySmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
    final tiles = [
      tile(
        Icons.people_alt_outlined,
        l10n.translate('contacts'),
        l10n.translate('exploreContactsDesc'),
        '/list',
      ),
      tile(
        Icons.public_rounded,
        l10n.translate('sameDay'),
        l10n.translate('exploreSameDayDesc'),
        '/same-day',
        tone: Tone.accent,
      ),
      tile(
        Icons.wb_sunny_outlined,
        l10n.translate('myDay'),
        l10n.translate('exploreMyDayDesc'),
        '/my-day',
        tone: Tone.accent,
      ),
      tile(
        Icons.blur_on_rounded,
        l10n.translate('constellation'),
        l10n.translate('exploreConstellationDesc'),
        '/constellation',
      ),
    ];
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) const SizedBox(height: Space.s),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[i]),
                const SizedBox(width: Space.s),
                Expanded(child: tiles[i + 1]),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
