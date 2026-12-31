import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../utils/avatar.dart';
import 'avatar_view.dart';
import 'ui/glass.dart';

/// Choix d'un avatar : le visage, la carnation, le fond. Renvoie null si
/// la personne referme sans valider.
Future<Avatar?> showAvatarPicker(
  BuildContext context, {
  Avatar? initial,
  String? note,
}) => showGlassSheet<Avatar>(
  context,
  expand: true,
  builder: (_) => _AvatarPicker(initial, note),
);

class _AvatarPicker extends StatefulWidget {
  final Avatar? initial;
  final String? note;
  const _AvatarPicker(this.initial, this.note);

  @override
  State<_AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<_AvatarPicker> {
  late Avatar _avatar = widget.initial ?? const Avatar('person', tone: 3);

  void _set(Avatar a) {
    HapticFeedback.selectionClick();
    setState(() => _avatar = a);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;

    Widget dot({
      required String label,
      required bool selected,
      required List<Color> colors,
      required VoidCallback onTap,
    }) => Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox(
          width: 40,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              width: selected ? 36 : 28,
              height: selected ? 36 : 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
                border: Border.all(
                  color: selected ? c.primary : c.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Column(
      children: [
        Text(l10n.translate('chooseAvatar'), style: t.titleLarge),
        const SizedBox(height: Space.xl),
        AvatarView(avatar: _avatar, size: 132, animated: true),
        const SizedBox(height: Space.m),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= Avatar.tones; i++)
              dot(
                label: '${l10n.translate('skinTone')} $i',
                selected: _avatar.tone == i,
                colors: [
                  Color(Avatar.toneColors[i - 1]),
                  Color(Avatar.toneColors[i - 1]),
                ],
                onTap: () => _set(_avatar.copyWith(tone: i)),
              ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (i, (top, bottom)) in Avatar.backdrops.indexed)
              Flexible(
                child: dot(
                  label: '${l10n.translate('backdrop')} ${i + 1}',
                  selected: _avatar.backdrop == i,
                  colors: [Color(top), Color(bottom)],
                  onTap: () => _set(_avatar.copyWith(backdrop: i)),
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.s),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(
              Space.page,
              Space.s,
              Space.page,
              Space.l,
            ),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 84,
              mainAxisSpacing: Space.m,
              crossAxisSpacing: Space.m,
            ),
            itemCount: Avatar.faces.length,
            itemBuilder: (_, i) {
              final face = Avatar.faces[i], selected = face == _avatar.face;
              return Semantics(
                button: true,
                selected: selected,
                label: '${l10n.translate('face')} ${i + 1}',
                child: GestureDetector(
                  key: ValueKey(face),
                  onTap: () => _set(_avatar.copyWith(face: face)),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? c.primary : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (_, box) => AvatarView(
                        avatar: _avatar.copyWith(face: face),
                        size: box.biggest.shortestSide,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.page,
            Space.s,
            Space.page,
            Space.l,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.note != null) ...[
                Text(
                  widget.note!,
                  style: t.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: Space.s),
              ],
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_avatar),
                child: Text(l10n.translate('useThisAvatar')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
