import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/contact.dart';
import '../providers/contact_provider.dart';
import '../providers/profile_provider.dart';
import '../services/analytics_service.dart';
import '../services/message_repository.dart';
import '../theme/app_theme.dart';
import '../utils/avatar.dart';
import '../utils/call_name.dart';
import '../utils/card_mood.dart';
import '../utils/surprise_link.dart';
import '../utils/whatsapp.dart';
import '../widgets/avatar_picker.dart';
import '../widgets/avatar_view.dart';
import '../widgets/ui/components.dart';
import '../widgets/ui/glass.dart';
import 'celebration_screen.dart';

/// Composer une surprise : une ambiance, un message, une signature. Le
/// proche reçoit un lien et l'ouvre sans installer l'app.
class SurpriseScreen extends StatefulWidget {
  final Contact contact;

  /// Message déjà choisi dans la feuille de message.
  final String? message;

  /// Remplaçable dans les tests.
  final MessageRepository? messages;

  const SurpriseScreen({
    super.key,
    required this.contact,
    this.message,
    this.messages,
  });

  @override
  State<SurpriseScreen> createState() => _SurpriseScreenState();
}

class _SurpriseScreenState extends State<SurpriseScreen> {
  late final _repo = widget.messages ?? MessageRepository();
  late final _to = callName(widget.contact.name);
  late final _message = TextEditingController(text: widget.message ?? '');
  final _from = TextEditingController();
  Avatar? _avatar;
  late CardMood _mood = cardMoodFor(widget.contact.relation);

  @override
  void initState() {
    super.initState();
    AnalyticsService().logScreenView(screenName: 'SurpriseScreen');
    final me = context.read<ProfileProvider>().profile;
    _avatar = Avatar.parse(me?.avatar);
    _from.text = me?.givenName?.trim().isNotEmpty == true
        ? me!.givenName!.trim()
        : callName(me?.name ?? '');
    if (_message.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _anotherMessage());
    }
  }

  @override
  void dispose() {
    _message.dispose();
    _from.dispose();
    super.dispose();
  }

  Future<void> _anotherMessage() async {
    final lang = AppLocalizations.of(context).locale.languageCode;
    final text = await _repo.getRandomForRelation(
      widget.contact.relation,
      _to,
      lang: lang,
    );
    if (mounted) setState(() => _message.text = text);
  }

  /// Ouvre la vraie page, telle que le proche la verra. Sans navigateur
  /// disponible : la célébration de l'app.
  Future<void> _preview() async {
    FocusScope.of(context).unfocus();
    try {
      if (await launchUrl(
        _link(AppLocalizations.of(context)),
        mode: LaunchMode.inAppBrowserView,
      )) {
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).push(
      CelebrationScreen.route(
        CelebrationScreen(
          name: _to,
          message: _message.text.trim(),
          from: _from.text,
          mood: _mood,
        ),
      ),
    );
  }

  Uri _link(AppLocalizations l10n) => Surprise(
    to: _to,
    message: _message.text,
    from: _from.text,
    mood: _mood,
    lang: l10n.locale.languageCode,
    avatar: _avatar,
  ).link;

  String _text(AppLocalizations l10n) => l10n
      .translate('surpriseInvite')
      .replaceAll('{name}', _to)
      .replaceAll('{link}', _link(l10n).toString());

  Future<void> _pickAvatar() async {
    FocusScope.of(context).unfocus();
    final picked = await showAvatarPicker(context, initial: _avatar);
    if (picked != null && mounted) setState(() => _avatar = picked);
  }

  /// Le proche a été fêté : plus de relance ce soir.
  Future<void> _sent() async {
    AnalyticsService().logSurpriseSent();
    HapticFeedback.mediumImpact();
    final provider = context.read<ContactProvider>();
    await markWishedIfDue(provider, widget.contact);
  }

  Future<void> _whatsapp() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final code = context.read<ProfileProvider>().profile?.countryCode;
    final uri = whatsappUri(
      _text(l10n),
      phone: widget.contact.phone,
      dialCode: code == null ? null : Country.tryParse(code)?.phoneCode,
    );
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!mounted) return;
    if (ok) {
      await _sent();
    } else {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.translate('whatsappUnavailable'))),
      );
    }
  }

  Future<void> _share() async {
    final result = await SharePlus.instance.share(
      ShareParams(text: _text(AppLocalizations.of(context))),
    );
    if (mounted && result.status == ShareResultStatus.success) await _sent();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final ready = _message.text.trim().isNotEmpty;

    return AppScaffold(
      title: Text(l10n.translate('surpriseFor').replaceAll('{name}', _to)),
      bottomBar: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: ready ? _whatsapp : null,
              icon: const Icon(Icons.chat_outlined, size: 18),
              label: Text(l10n.translate('sendWhatsapp')),
            ),
          ),
          const SizedBox(width: Space.s),
          IconButton.outlined(
            tooltip: l10n.translate('shareOtherwise'),
            style: IconButton.styleFrom(
              minimumSize: const Size(52, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.control),
              ),
            ),
            onPressed: ready ? _share : null,
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: AppScaffold.pagePadding(context),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          // Ce que le proche verra en ouvrant le lien.
          Semantics(
            button: true,
            label: l10n.translate('preview'),
            child: GestureDetector(
              onTap: ready ? _preview : null,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.sheet),
                child: SizedBox(
                  height: 270,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Image tirée de la vraie page (web/tools/shot.mjs).
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 450),
                        child: Image.asset(
                          'assets/surprise/${_mood.name}.webp',
                          key: ValueKey(_mood),
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                          gaplessPlayback: true,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x8C000000),
                              Color(0x00000000),
                              Color(0x00000000),
                              Color(0x8C000000),
                            ],
                            stops: [0, 0.34, 0.72, 1],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(Space.l),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              l10n
                                  .translate(
                                    _from.text.trim().isEmpty
                                        ? 'giftFromSomeone'
                                        : 'giftFrom',
                                  )
                                  .replaceAll('{name}', _to)
                                  .replaceAll('{from}', _from.text.trim()),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleMedium?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.play_circle_outline_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: Space.s),
                                Text(
                                  l10n.translate('preview'),
                                  style: t.labelLarge?.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SectionHeader(l10n.translate('mood')),
          Row(
            children: [
              for (final m in CardMood.values) ...[
                if (m != CardMood.values.first) const SizedBox(width: Space.s),
                Expanded(
                  child: _MoodSwatch(
                    mood: m,
                    selected: m == _mood,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _mood = m);
                    },
                  ),
                ),
              ],
            ],
          ),
          SectionHeader(
            l10n.translate('yourMessage'),
            actionLabel: l10n.translate('anotherIdea'),
            onAction: _anotherMessage,
          ),
          TextField(
            controller: _message,
            minLines: 4,
            maxLines: 9,
            maxLength: Surprise.maxMessage,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            // Le compteur n'apparaît qu'en approchant de la limite.
            buildCounter:
                (
                  _, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) => currentLength < Surprise.maxMessage - 100
                ? null
                : Text('$currentLength/$maxLength', style: t.bodySmall),
            decoration: InputDecoration(
              hintText: l10n.translate('writeYourMessage'),
            ),
          ),
          const SizedBox(height: Space.m),
          Row(
            children: [
              Semantics(
                button: true,
                label: l10n.translate('chooseAvatar'),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _pickAvatar,
                  child: _avatar == null
                      ? CircleAvatar(
                          radius: 28,
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.secondaryContainer,
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSecondaryContainer,
                          child: const Icon(Icons.add_reaction_outlined),
                        )
                      : AvatarView(avatar: _avatar!, size: 56, animated: true),
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: TextField(
                  controller: _from,
                  maxLength: Surprise.maxName,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.translate('signature'),
                    prefixIcon: const Icon(Icons.draw_outlined),
                    counterText: '',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.m),
          Text(l10n.translate('surprisePrivacy'), style: t.bodySmall),
        ],
      ),
    );
  }
}

/// Note le souhait comme envoyé si l'anniversaire est aujourd'hui ou vient
/// de passer (un message envoyé une semaine avant n'en est pas un).
Future<void> markWishedIfDue(ContactProvider provider, Contact contact) async {
  final id = contact.id;
  if (id == null) return;
  final due =
      provider.upcoming(0).any((c) => c.id == id) ||
      provider.belated(7).any((e) => e.$1.id == id);
  if (due) await provider.setWished(id, true);
}

class _MoodSwatch extends StatelessWidget {
  final CardMood mood;
  final bool selected;
  final VoidCallback onTap;
  const _MoodSwatch({
    required this.mood,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.control),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              height: selected ? 60 : 52,
              margin: EdgeInsets.symmetric(vertical: selected ? 0 : 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.control),
                image: DecorationImage(
                  image: AssetImage('assets/surprise/${mood.name}.webp'),
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, 0.3),
                ),
                border: Border.all(
                  color: selected ? c.secondary : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              l10n.translate('mood_${mood.name}'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w700 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
