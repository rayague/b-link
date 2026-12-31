import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/user_profile.dart';
import '../providers/profile_provider.dart';
import '../services/meetup_service.dart';
import '../theme/app_theme.dart';
import '../utils/city.dart';
import '../utils/meetup_idea.dart';
import '../widgets/emoji3d.dart';
import '../widgets/meetups/meetup_card.dart';
import '../widgets/ui/components.dart';
import '../widgets/ui/glass.dart';
import 'meetup_detail_screen.dart';
import 'meetups_screen.dart' show isAdultProfile;

/// Formulaire « Organiser une rencontre » : la carte se dessine en direct
/// pendant qu'on le remplit. Une idée choisie avant remplit presque tout.
class MeetupFormScreen extends StatefulWidget {
  final MeetupIdea? idea;
  final bool online;
  final MeetupService? service;
  const MeetupFormScreen(
      {super.key, this.idea, this.online = false, this.service});

  @override
  State<MeetupFormScreen> createState() => _MeetupFormScreenState();
}

class _MeetupFormScreenState extends State<MeetupFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _place = TextEditingController();
  final _link = TextEditingController();
  final _description = TextEditingController();
  late bool _online = widget.online;
  late MeetupIdea _idea;
  late DateTime _startsAt;
  bool _dateChosen = false, _ready = false;
  bool _adultsOnly = false, _audienceChosen = false;
  int _max = 6;
  bool _saving = false;

  UserProfile? get _me => context.read<ProfileProvider>().profile;
  bool get _hasCity => cityKey(_me?.countryCode, _me?.birthCity) != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    // Sans ville connue, seule une rencontre en ligne est possible.
    if (!_hasCity) _online = true;
    final wanted = widget.idea;
    _idea = wanted != null && wanted.online == _online
        ? wanted
        : MeetupIdea.suggestions(online: _online, adult: isAdultProfile(_me))
            .first;
    _fill();
    for (final c in [_title, _place, _link]) {
      c.addListener(() => setState(() {}));
    }
  }

  /// Remplace titre et invitation, sauf s'ils ont été réécrits à la main.
  void _fill([MeetupIdea? previous]) {
    final l10n = AppLocalizations.of(context);
    void put(TextEditingController c, String prefix) {
      if (c.text.trim().isEmpty ||
          previous != null &&
              c.text == l10n.translate('$prefix${previous.id}')) {
        c.text = l10n.translate('$prefix${_idea.id}');
      }
    }

    put(_title, 'idea_');
    put(_description, 'ideaDesc_');
    if (!_audienceChosen) _adultsOnly = _idea.adults;
    if (!_dateChosen) {
      _startsAt = MeetupIdea.suggestedDate(
          _me?.birthDate ?? DateTime.now(), _idea.hour, DateTime.now());
    }
  }

  void _pick(MeetupIdea idea) {
    if (idea.id == _idea.id) return;
    HapticFeedback.selectionClick();
    setState(() {
      final previous = _idea;
      _idea = idea;
      _fill(previous);
    });
  }

  void _setAudience(bool adultsOnly) => setState(() {
        _audienceChosen = true;
        _adultsOnly = adultsOnly;
      });

  void _setOnline(bool online) {
    if (online == _online) return;
    HapticFeedback.selectionClick();
    setState(() {
      _online = online;
      final previous = _idea;
      _idea = MeetupIdea.suggestions(online: online, adult: isAdultProfile(_me))
          .first;
      _fill(previous);
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    _link.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startsAt,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_startsAt));
    if (time == null || !mounted) return;
    setState(() {
      _dateChosen = true;
      _startsAt =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!_formKey.currentState!.validate()) return;
    if (!_startsAt.isAfter(DateTime.now())) {
      messenger.showSnackBar(
          SnackBar(content: Text(l10n.translate('meetupDateInPast'))));
      return;
    }
    final p = _me!;
    final link = _online ? CallLink.clean(_link.text) : null;
    setState(() => _saving = true);
    try {
      final id = await (widget.service ?? MeetupService()).create(
        title: _title.text,
        description: _description.text,
        placeHint: _online ? CallLink.serviceOf(link!)! : _place.text,
        birthDate: p.birthDate,
        cityKey: _online ? null : cityKey(p.countryCode, p.birthCity),
        cityName: _online ? null : p.birthCity,
        countryCode: _online ? null : p.countryCode,
        callLink: link,
        adultsOnly: _adultsOnly,
        theme: _idea.id,
        startsAt: _startsAt,
        maxAttendees: _max,
        creatorName: p.publicName ? p.name : null,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
              builder: (_) => MeetupDetailScreen(
                  meetupId: id, service: widget.service, celebrate: true)),
          result: true);
    } catch (e) {
      debugPrint('❌ Création de rencontre: $e');
      if (mounted) {
        messenger.showSnackBar(
            SnackBar(content: Text(l10n.translate('actionFailed'))));
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final me = context.watch<ProfileProvider>().profile;
    final adult = isAdultProfile(me);
    String? required(String? v, int min, int max) {
      final s = v?.trim() ?? '';
      if (s.length < min) return l10n.translate('fieldTooShort');
      if (s.length > max) return l10n.translate('fieldTooLong');
      return null;
    }

    final preview = Meetup(
      id: '',
      creatorUid: me?.uid ?? '',
      creatorName: me?.name,
      title: _title.text.trim().isEmpty
          ? l10n.translate('idea_${_idea.id}')
          : _title.text.trim(),
      description: '',
      placeHint: _online
          ? CallLink.serviceOf(CallLink.clean(_link.text) ?? '') ??
              l10n.translate('meetupCallSoon')
          : _place.text.trim().isEmpty
              ? l10n.translate('meetupPlaceField')
              : _place.text.trim(),
      birthDayKey: '',
      cityName: me?.birthCity,
      online: _online,
      adultsOnly: _adultsOnly,
      theme: _idea.id,
      startsAt: _startsAt,
      maxAttendees: _max,
      attendeeCount: 0,
    );

    return AppScaffold(
      title: Text(l10n.translate('organizeMeetup')),
      bottomBar: FilledButton.icon(
        onPressed: _saving || me == null ? null : _submit,
        icon: _saving
            ? const SizedBox.square(
                dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.celebration_rounded),
        label: Text(l10n.translate('publishMeetup')),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: AppScaffold.pagePadding(context, bottom: Space.xl),
          children: [
            MeetupCard(meetup: preview, preview: true),
            const SizedBox(height: Space.l),
            if (_hasCity)
              Row(children: [
                for (final (online, icon, key) in const [
                  (false, Icons.place_outlined, 'meetupInPerson'),
                  (true, Icons.videocam_outlined, 'meetupOnline'),
                ]) ...[
                  if (online) const SizedBox(width: Space.s),
                  Expanded(
                    child: _Choice(
                      on: _online == online,
                      icon: icon,
                      label: l10n.translate(key),
                      onTap: () => _setOnline(online),
                    ),
                  ),
                ],
              ])
            else
              NoticeCard(
                  icon: Icons.location_city_outlined,
                  text: l10n.translate('meetupsSetPlace')),
            SectionHeader(l10n.translate('meetupMood')),
            SizedBox(
              height: 72,
              child: ListView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                children: [
                  for (final idea in MeetupIdea.suggestions(
                      online: _online, adult: adult))
                    Padding(
                      padding: const EdgeInsets.only(right: Space.s),
                      child: _MoodButton(
                        idea: idea,
                        on: idea.id == _idea.id,
                        label: l10n.translate('idea_${idea.id}'),
                        onTap: () => _pick(idea),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.l),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _title,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                        labelText: l10n.translate('meetupTitleField'),
                        prefixIcon: const Icon(Icons.title_rounded)),
                    validator: (v) => required(v, 3, 80),
                  ),
                  const SizedBox(height: Space.xs),
                  if (_online) ...[
                    TextFormField(
                      key: const ValueKey('link'),
                      controller: _link,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: InputDecoration(
                          labelText: l10n.translate('meetupLinkField'),
                          helperText: l10n.translate('meetupLinkHelp'),
                          helperMaxLines: 3,
                          errorMaxLines: 3,
                          prefixIcon: const Icon(Icons.link_rounded)),
                      validator: (v) => CallLink.clean(v ?? '') == null
                          ? l10n.translate('meetupLinkInvalid')
                          : null,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => launchUrl(
                            Uri.parse('https://meet.google.com/new'),
                            mode: LaunchMode.externalApplication),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(l10n.translate('meetupLinkCreate')),
                      ),
                    ),
                  ] else
                    TextFormField(
                      key: const ValueKey('place'),
                      controller: _place,
                      maxLength: 100,
                      decoration: InputDecoration(
                          labelText: l10n.translate('meetupPlaceField'),
                          helperText: l10n.translate('meetupPlaceHelp'),
                          helperMaxLines: 2,
                          prefixIcon: const Icon(Icons.place_outlined)),
                      validator: (v) => required(v, 2, 100),
                    ),
                  const SizedBox(height: Space.s),
                  PickerField(
                    label: l10n.translate('meetupDateField'),
                    icon: Icons.event_outlined,
                    value: shortMeetupDate(context, _startsAt),
                    onTap: _pickDate,
                  ),
                  const SizedBox(height: Space.l),
                  Row(children: [
                    Expanded(
                        child: Text(l10n.translate('meetupMaxAttendees'),
                            style: t.bodyMedium)),
                    Text('$_max', style: t.titleLarge),
                  ]),
                  Slider(
                    value: _max.toDouble(),
                    min: 2,
                    max: 20,
                    divisions: 18,
                    label: '$_max',
                    onChanged: (v) => setState(() => _max = v.round()),
                  ),
                  TextFormField(
                    controller: _description,
                    maxLength: 500,
                    minLines: 3,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                        labelText: l10n.translate('meetupDescriptionField'),
                        alignLabelWithHint: true),
                  ),
                ],
              ),
            ),
            // La question n'a de sens que pour un organisateur majeur.
            if (adult) ...[
              SectionHeader(l10n.translate('meetupAudience')),
              IntrinsicHeight(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [

                Expanded(
                  child: _Choice(
                    on: !_adultsOnly,
                    icon: Icons.groups_2_outlined,
                    label: l10n.translate('openToAll'),
                    detail: l10n.translate('openToAllDesc'),
                    onTap: () => _setAudience(false),
                  ),
                ),
                const SizedBox(width: Space.s),
                Expanded(
                  child: _Choice(
                    on: _adultsOnly,
                    icon: Icons.verified_user_outlined,
                    label: l10n.translate('adultsOnly'),
                    detail: l10n.translate('adultsOnlyDesc'),
                    onTap: () => _setAudience(true),
                  ),
                ),
              ])),
            ],
            const SizedBox(height: Space.l),
            SafetyTipsCard(online: _online),
            const SizedBox(height: Space.s),
            Text(l10n.translate('meetupWhoSees'),
                textAlign: TextAlign.center,
                style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// Un choix parmi deux, en grande tuile.
class _Choice extends StatelessWidget {
  final bool on;
  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback onTap;
  const _Choice({
    required this.on,
    required this.icon,
    required this.label,
    this.detail,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: on,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.control + 2),
          color: c.primary.withValues(alpha: on ? 0.13 : 0.03),
          border: Border.all(
              width: 1.5,
              color: on ? c.primary : c.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.control + 2),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.all(Space.m),
              child: Column(children: [
                Icon(icon, color: on ? c.primary : c.onSurfaceVariant),
                const SizedBox(height: 6),
                Text(label,
                    textAlign: TextAlign.center, style: t.titleSmall),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(detail!,
                      textAlign: TextAlign.center, style: t.bodySmall),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _MoodButton extends StatelessWidget {
  final MeetupIdea idea;
  final bool on;
  final String label;
  final VoidCallback onTap;
  const _MoodButton(
      {required this.idea,
      required this.on,
      required this.label,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedScale(
            scale: on ? 1 : 0.86,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.card),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    idea.top.withValues(alpha: on ? 1 : 0.45),
                    idea.bottom.withValues(alpha: on ? 1 : 0.35),
                  ],
                ),
                border: Border.all(
                    width: 2.5,
                    color: on
                        ? Theme.of(context).colorScheme.onSurface
                        : Colors.transparent),
              ),
              child: Emoji3D(idea.emoji, size: 44),
            ),
          ),
        ),
      );
}
