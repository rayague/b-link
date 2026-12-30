import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../l10n/zodiac_content.dart';
import '../models/contact.dart';
import '../providers/contact_provider.dart';
import '../providers/locale_provider.dart';
import '../services/analytics_service.dart';
import '../services/phone_contacts_service.dart';
import '../theme/app_theme.dart';
import '../utils/birthday.dart';
import '../utils/birthday_labels.dart';
import '../utils/relations.dart';
import '../utils/zodiac.dart';
import '../widgets/contact_avatar.dart';
import '../widgets/contact_form.dart';
import '../widgets/message_sheet.dart';
import '../widgets/countdown_ring.dart';
import '../widgets/ui/components.dart';
import '../widgets/ui/glass.dart';
import 'surprise_screen.dart';

/// Fiche d'un contact : prochain anniversaire, message, appel, modification.
class ContactDetailScreen extends StatefulWidget {
  const ContactDetailScreen({super.key});

  @override
  State<ContactDetailScreen> createState() => _ContactDetailScreenState();
}

class _ContactDetailScreenState extends State<ContactDetailScreen> {
  Contact? _initial;

  @override
  void initState() {
    super.initState();
    AnalyticsService().logScreenView(screenName: 'ContactDetailScreen');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Lu une seule fois : didChangeDependencies est rappelé à chaque
    // changement de thème ou de langue.
    _initial ??= ModalRoute.of(context)?.settings.arguments as Contact?;
  }

  Future<void> _edit(Contact contact) {
    final l10n = AppLocalizations.of(context);
    final provider = context.read<ContactProvider>();
    final locale = context.read<LocaleProvider>().locale.languageCode;
    final messenger = ScaffoldMessenger.of(context);
    return showGlassSheet<void>(
      context,
      builder: (sheet) => SingleChildScrollView(
        padding:
            const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.translate('editContact'),
                style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: Space.l),
            ContactForm(
              initial: contact,
              submitLabel: l10n.translate('save'),
              onSubmit: (draft) async {
                await provider.updateContact(draft, locale: locale);
                if (!sheet.mounted) return;
                Navigator.of(sheet).pop();
                messenger.showSnackBar(SnackBar(
                    content: Text(l10n.translate('contactUpdated'))));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(Contact contact) async {
    final l10n = AppLocalizations.of(context);
    final provider = context.read<ContactProvider>();
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.translate('deleteContactTitle')),
        content: Text(l10n
            .translate('deleteContactBody')
            .replaceAll('{name}', contact.name)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.translate('cancel'))),
          TextButton(
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.translate('delete')),
          ),
        ],
      ),
    );
    if (ok != true || contact.id == null) return;
    navigator.pop();
    await provider.deleteContact(contact.id!);
  }

  /// Ouvre l'éditeur de contacts du téléphone, pré-rempli (nom, numéro,
  /// anniversaire). Aucune permission n'est nécessaire.
  Future<void> _saveToPhone(Contact contact) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (await PhoneContactsService().openCreator(contact)) {
        messenger.showSnackBar(
            SnackBar(content: Text(l10n.translate('savedToPhone'))));
      }
    } catch (e) {
      debugPrint('❌ Enregistrement dans le carnet: $e');
      messenger.showSnackBar(
          SnackBar(content: Text(l10n.translate('actionFailed'))));
    }
  }

  Future<void> _call(Contact contact) async {
    AnalyticsService()
        .logCallInitiated(relation: contact.relation, hasPhone: true);
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).translate('callFailed');
    // Pas de canLaunchUrl : depuis Android 11 il répond « non » pour tel:
    // sans déclaration dans le manifeste, et le bouton ne faisait rien.
    final uri = Uri(
        scheme: 'tel', path: contact.phone!.replaceAll(RegExp(r'[^0-9+*#]'), ''));
    var ok = false;
    try {
      ok = await launchUrl(uri);
    } catch (_) {}
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(failed)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final initial = _initial;
    // Version à jour après une modification.
    final contact = initial?.id == null
        ? initial
        : context.watch<ContactProvider>().byId(initial!.id!) ?? initial;

    if (contact == null) {
      return AppScaffold(
        body: Center(
          child: EmptyState(
              icon: Icons.person_off_outlined,
              title: l10n.translate('contactNotFound')),
        ),
      );
    }

    final birth = parseBirthDate(contact.date);
    final now = DateTime.now();
    final days = birth == null ? null : daysUntilBirthday(birth, now);
    final age = birth == null ? null : ageAtNextBirthday(birth, now);
    final hasPhone = contact.phone?.trim().isNotEmpty == true;
    final sign = birth == null ? null : Zodiac.computeZodiac(birth);
    // Le jour même, ou dans la semaine qui suit : souhaité ou pas encore ?
    final due = birth != null && daysSinceBirthday(birth, now) <= 7;

    return AppScaffold(
      actions: [
        IconButton(
          tooltip: l10n.translate('edit'),
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _edit(contact),
        ),
        PopupMenuButton<String>(
          onSelected: (v) => v == 'phone'
              ? _saveToPhone(contact)
              : _delete(contact),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'phone',
              child: Text(l10n.translate('saveToPhone')),
            ),
            PopupMenuItem(
              value: 'delete',
              child: Text(l10n.translate('delete'),
                  style: TextStyle(color: c.error)),
            ),
          ],
        ),
      ],
      body: ListView(
        padding: AppScaffold.pagePadding(context),
        children: [
          GlassCard(
            padding: const EdgeInsets.all(Space.xl),
            tint: days == 0 ? c.secondary : null,
            child: Column(
              children: [
                if (days == null)
                  ContactAvatar(
                      name: contact.name, imagePath: contact.imageUri, size: 88)
                else
                  CountdownRing(
                    days: days,
                    size: 148,
                    child: Hero(
                      tag: 'contact-${contact.id}',
                      child: ContactAvatar(
                          name: contact.name,
                          imagePath: contact.imageUri,
                          size: 92),
                    ),
                  ),
                const SizedBox(height: Space.m),
                Text(contact.name,
                    style: t.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: Space.s),
                Pill(relationLabel(l10n, contact.relation)),
                if (days != null) ...[
                  const SizedBox(height: Space.xl),
                  if (days == 0)
                    Text(
                      age == null
                          ? l10n.translate('birthdayToday')
                          : l10n
                              .translate('turnsAgeToday')
                              .replaceAll('{age}', '$age'),
                      style: t.titleMedium?.copyWith(color: c.secondary),
                      textAlign: TextAlign.center,
                    )
                  else ...[
                    DaysLeft(
                        days: days,
                        label:
                            l10n.translate(days == 1 ? 'dayLeft' : 'daysLeft')),
                    if (age != null)
                      Text(
                        l10n.translate('willTurnAge').replaceAll('{age}', '$age'),
                        style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                      ),
                  ],
                ],
                const SizedBox(height: Space.xl),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => showBirthdayMessageSheet(context,
                            name: contact.name,
                            relation: contact.relation,
                            phone: contact.phone,
                            contact: contact),
                        icon: const Icon(Icons.edit_note_rounded),
                        label: Text(l10n.translate('writeMessage')),
                      ),
                    ),
                    if (hasPhone) ...[
                      const SizedBox(width: Space.s),
                      IconButton.outlined(
                        tooltip: l10n.translate('call'),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(52, 52),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(Radii.control)),
                          side: BorderSide(color: c.outline),
                        ),
                        onPressed: () => _call(contact),
                        icon: const Icon(Icons.call_outlined),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: Space.s),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => SurpriseScreen(contact: contact))),
                    icon: const Icon(Icons.redeem_outlined, size: 20),
                    label: Text(l10n.translate('sendSurprise')),
                  ),
                ),
                if (due && contact.id != null) ...[
                  const SizedBox(height: Space.s),
                  WishedChip(contact: contact),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.m),
          _GiftIdeas(contact: contact),
          const SizedBox(height: Space.m),
          GlassCard(
            padding: const EdgeInsets.symmetric(
                horizontal: Space.l, vertical: Space.s),
            child: Column(
              children: [
                if (birth != null)
                  InfoRow(
                      icon: Icons.cake_outlined,
                      label: l10n.translate('birthDate'),
                      value: fullDateLabel(l10n, birth)),
                if (sign != null) ...[
                  const CardDivider(),
                  InfoRow(
                      icon: Icons.auto_awesome_outlined,
                      label: l10n.translate('zodiacSign'),
                      value: ZodiacContent.name(sign, l10n.locale.languageCode)),
                ],
                if (hasPhone) ...[
                  const CardDivider(),
                  InfoRow(
                      icon: Icons.phone_outlined,
                      label: l10n.translate('phone'),
                      value: contact.phone!),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// « Souhaité » : coché tout seul après un envoi, modifiable à la main (un
/// appel ou une visite comptent aussi).
class WishedChip extends StatelessWidget {
  final Contact contact;
  const WishedChip({super.key, required this.contact});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final wished = ContactProvider.isWished(contact);
    return FilterChip(
      avatar: Icon(
          wished ? Icons.check_circle_rounded : Icons.circle_outlined,
          size: 18,
          color: Theme.of(context).colorScheme.secondary),
      showCheckmark: false,
      label: Text(l10n.translate(wished ? 'wished' : 'markWished')),
      selected: wished,
      onSelected: (v) {
        HapticFeedback.lightImpact();
        context.read<ContactProvider>().setWished(contact.id!, v);
      },
    );
  }
}

/// Idées cadeaux notées au fil de l'année, enregistrées en quittant le
/// champ ou l'écran.
class _GiftIdeas extends StatefulWidget {
  final Contact contact;
  const _GiftIdeas({required this.contact});

  @override
  State<_GiftIdeas> createState() => _GiftIdeasState();
}

class _GiftIdeasState extends State<_GiftIdeas> {
  late final _text = TextEditingController(text: widget.contact.notes ?? '');
  late final _focus = FocusNode()..addListener(_onFocus);
  late final ContactProvider _provider = context.read<ContactProvider>();

  @override
  void initState() {
    super.initState();
    _provider; // lu ici : dispose() n'a plus accès au contexte
  }

  @override
  void didUpdateWidget(_GiftIdeas old) {
    super.didUpdateWidget(old);
    // Modifié sur un autre appareil pendant que l'écran est ouvert.
    if (!_focus.hasFocus && widget.contact.notes != old.contact.notes) {
      _text.text = widget.contact.notes ?? '';
    }
  }

  @override
  void dispose() {
    _save();
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (!_focus.hasFocus) _save();
  }

  void _save() {
    final id = widget.contact.id;
    final current = id == null ? null : _provider.byId(id);
    if (current == null) return; // supprimé entre-temps
    final notes = _text.text.trim();
    if (notes == (current.notes ?? '')) return;
    _provider
        .updateContact(current.copyWith(notes: notes.isEmpty ? null : notes));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(Icons.lightbulb_outline_rounded,
                  tone: Tone.accent, size: 36),
              const SizedBox(width: Space.m),
              Expanded(
                  child: Text(l10n.translate('giftIdeas'),
                      style: t.titleSmall)),
            ],
          ),
          const SizedBox(height: Space.s),
          TextField(
            controller: _text,
            focusNode: _focus,
            minLines: 1,
            maxLines: 6,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: l10n.translate('giftIdeasHint'),
              counterText: '',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: Space.s),
            ),
          ),
        ],
      ),
    );
  }
}
