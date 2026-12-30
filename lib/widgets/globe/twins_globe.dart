import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/user_profile.dart';
import '../../theme/app_theme.dart';
import '../profile_avatar.dart';
import '../ui/country_sheet.dart';
import '../ui/glass.dart';
import 'globe_math.dart';
import 'live_globe.dart';

typedef Twin = Map<String, dynamic>;

bool _flag(dynamic v) => v == true || v == 1;

/// Nom affichable d'un membre, vide s'il a choisi de le cacher.
String twinName(Twin t) =>
    _flag(t['publicName']) ? (t['name'] as String? ?? '') : '';

/// Range les membres par pays. Seuls ceux qui montrent leur pays ont un
/// `countryCode` dans l'annuaire : les autres ne sont jamais placés.
Map<String, List<Twin>> twinsByCountry(List<Twin> twins) {
  final out = <String, List<Twin>>{};
  for (final t in twins) {
    final code = (t['countryCode'] as String?)?.toUpperCase();
    if (code != null && countryPoint(code) != null) {
      (out[code] ??= []).add(t);
    }
  }
  return out;
}

/// « Où sont ceux qui fêtent le même jour que moi ? » : le globe, et la
/// carte du pays que l'on touche.
class TwinsGlobe extends StatefulWidget {
  final UserProfile? me;
  final List<Twin> twins;
  final bool loading;

  /// Pays ou continent filtré, que le globe va montrer.
  final EarthPoint? focus;
  final ValueChanged<Twin> onOpen;
  final DateTime? now;

  const TwinsGlobe({
    super.key,
    required this.me,
    required this.twins,
    required this.loading,
    required this.onOpen,
    this.focus,
    this.now,
  });

  @override
  State<TwinsGlobe> createState() => _TwinsGlobeState();
}

class _TwinsGlobeState extends State<TwinsGlobe> {
  static const _homeId = '@home';
  String? _selected;
  late Map<String, List<Twin>> _countries = twinsByCountry(widget.twins);

  @override
  void didUpdateWidget(TwinsGlobe old) {
    super.didUpdateWidget(old);
    _countries = twinsByCountry(widget.twins);
    if (_selected != null &&
        _selected != _homeId &&
        !_countries.containsKey(_selected)) {
      _selected = null;
    }
  }

  String _countryName(String code) {
    final c = Country.tryParse(code);
    return c == null ? code : countryLabel(context, c);
  }

  String _people(AppLocalizations l10n, int n) => l10n
      .translate(n == 1 ? 'globeOne' : 'globeMany')
      .replaceAll('{count}', '$n');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final me = widget.me;
    final home = countryPoint(me?.countryCode);
    final myCode = me?.countryCode?.toUpperCase();
    final hidden = widget.twins.length -
        _countries.values.fold<int>(0, (n, l) => n + l.length);

    final spots = [
      for (final e in _countries.entries)
        GlobeSpot(
          id: e.key,
          at: countryPoint(e.key)!,
          label: '${_countryName(e.key)}, ${_people(l10n, e.value.length)}',
          weight: e.value.length,
          child: _Face(
            uid: e.value.first['uid'] as String?,
            name: twinName(e.value.first),
            avatar: e.value.first['avatar'] as String?,
            showPhoto: e.value.first['publicPhoto'] == true,
            count: e.value.length,
          ),
        ),
      // Soi-même, tant que personne d'autre n'occupe la place.
      if (me != null && home != null && !_countries.containsKey(myCode))
        GlobeSpot(
          id: _homeId,
          at: home,
          label: l10n.translate('globeYou'),
          weight: 1 << 20,
          child: _Face(
            uid: me.uid,
            name: me.name,
            avatar: me.avatar,
            showPhoto: true,
            count: 1,
            mine: true,
          ),
        ),
    ];

    final Widget below;
    if (_selected == _homeId && me != null) {
      below = _Card(
        key: const ValueKey(_homeId),
        flag: Country.tryParse(myCode!)?.flagEmoji,
        title: l10n.translate('globeYou'),
        subtitle: _countryName(myCode),
        onClose: () => setState(() => _selected = null),
      );
    } else if (_countries[_selected] case final people?) {
      below = _Card(
        key: ValueKey(_selected),
        flag: Country.tryParse(_selected!)?.flagEmoji,
        title: _countryName(_selected!),
        subtitle: _people(l10n, people.length),
        people: people,
        onOpen: widget.onOpen,
        onClose: () => setState(() => _selected = null),
      );
    } else {
      below = Padding(
        key: const ValueKey('hint'),
        padding: const EdgeInsets.symmetric(horizontal: Space.xl),
        child: Text(
          [
            l10n.translate(
                _countries.isEmpty ? 'globeHintEmpty' : 'globeHint'),
            if (!widget.loading && hidden > 0)
              l10n
                  .translate(hidden == 1 ? 'globeHiddenOne' : 'globeHiddenMany')
                  .replaceAll('{count}', '$hidden'),
          ].join('\n'),
          textAlign: TextAlign.center,
          style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
        ),
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    return Column(children: [
      SizedBox(
        width: double.infinity,
        height: (width * 0.96).clamp(280.0, 460.0),
        child: LiveGlobe(
          spots: spots,
          home: home,
          selected: _selected,
          focus: widget.focus,
          now: widget.now,
          onSelect: (id) => setState(() => _selected = id),
        ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current]),
          child: below,
        ),
      ),
    ]);
  }
}

/// Un visage cerclé de blanc (ou d'or pour soi), avec le nombre de personnes.
class _Face extends StatelessWidget {
  final String? uid;
  final String name;
  final String? avatar;
  final bool showPhoto, mine;
  final int count;

  const _Face({
    required this.uid,
    required this.name,
    required this.avatar,
    required this.showPhoto,
    required this.count,
    this.mine = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Stack(alignment: Alignment.center, children: [
      Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: mine ? Brand.goldSoft : Colors.white,
          boxShadow: const [
            BoxShadow(
                color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 4))
          ],
        ),
        alignment: Alignment.center,
        child: ProfileAvatar(
          uid: uid,
          name: name.isEmpty ? '?' : name,
          avatar: avatar,
          showPhoto: showPhoto,
          size: 41,
        ),
      ),
      if (count > 1)
        Positioned(
          right: 0,
          top: 0,
          child: Container(
            constraints: const BoxConstraints(minWidth: 21, minHeight: 21),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Brand.goldSoft,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Text('$count',
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Brand.ink, fontWeight: FontWeight.w700, height: 1)),
          ),
        ),
      if (mine)
        Positioned(
          right: 2,
          bottom: 2,
          child: Icon(Icons.home_rounded,
              size: 17,
              color: c.brightness == Brightness.dark
                  ? Brand.goldSoft
                  : Brand.slate,
              shadows: const [
                Shadow(color: Colors.white, blurRadius: 3),
                Shadow(color: Colors.white, blurRadius: 3),
              ]),
        ),
    ]);
  }
}

/// Le pays touché et ceux qui y vivent.
class _Card extends StatelessWidget {
  final String? flag;
  final String title, subtitle;
  final List<Twin> people;
  final ValueChanged<Twin>? onOpen;
  final VoidCallback onClose;

  const _Card({
    super.key,
    required this.flag,
    required this.title,
    required this.subtitle,
    required this.onClose,
    this.people = const [],
    this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.page),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.xs, Space.m),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (flag != null) ...[
              Text(flag!, style: const TextStyle(fontSize: 26)),
              const SizedBox(width: Space.m),
            ],
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.titleMedium),
                    Text(subtitle,
                        style:
                            t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                  ]),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: onClose,
            ),
          ]),
          if (people.isNotEmpty) ...[
            const SizedBox(height: Space.s),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final p in people.take(30))
                  InkWell(
                    borderRadius: BorderRadius.circular(Radii.control),
                    onTap: () => onOpen?.call(p),
                    child: Padding(
                      padding: const EdgeInsets.all(Space.xs),
                      child: SizedBox(
                        width: 72,
                        child: Column(children: [
                          ProfileAvatar(
                            uid: p['uid'] as String?,
                            name: twinName(p).isEmpty ? '?' : twinName(p),
                            avatar: p['avatar'] as String?,
                            showPhoto: p['publicPhoto'] == true,
                            size: 52,
                          ),
                          const SizedBox(height: Space.xs),
                          Text(
                            twinName(p).isEmpty
                                ? l10n.translate('globeAnonymous')
                                : twinName(p).split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.labelMedium,
                          ),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}
