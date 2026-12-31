import 'package:flutter/material.dart';
import 'package:country_picker/country_picker.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/contact.dart';
import '../providers/contact_provider.dart';
import '../providers/profile_provider.dart';
import '../screens/surprise_screen.dart';
import '../services/analytics_service.dart';
import '../services/message_repository.dart';
import '../theme/app_theme.dart';
import '../utils/call_name.dart';
import '../utils/relations.dart';
import '../utils/whatsapp.dart';
import 'greeting_card.dart';
import 'ui/components.dart';
import 'ui/glass.dart';

/// Feuille « message d'anniversaire » : un message tiré de la banque, à
/// envoyer sur WhatsApp (directement au contact si [phone] est connu), à
/// retoucher, copier, remplacer par un autre ou transformer en carte ou en
/// surprise. Partagée par l'accueil, la fiche contact et l'annuaire.
///
/// Avec [contact], l'envoi note l'anniversaire comme souhaité.
Future<void> showBirthdayMessageSheet(
  BuildContext context, {
  required String name,
  required String relation,
  String? phone,
  Contact? contact,
}) {
  return showGlassSheet<void>(
    context,
    builder: (_) => _MessageSheet(
        name: callName(name),
        relation: relation,
        phone: phone,
        contact: contact),
  );
}

class _MessageSheet extends StatefulWidget {
  final String name;
  final String relation;
  final String? phone;
  final Contact? contact;
  const _MessageSheet(
      {required this.name,
      required this.relation,
      this.phone,
      this.contact});

  @override
  State<_MessageSheet> createState() => _MessageSheetState();
}

class _MessageSheetState extends State<_MessageSheet> {
  /// Trois boutons côte à côte : marges réduites pour que les libellés
  /// tiennent sur une ligne.
  static final _compact = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: Space.s));

  final _repo = MessageRepository();

  /// Le message proposé, que l'on peut retoucher.
  final _text = TextEditingController();
  bool _loaded = false;

  String? get _message {
    final t = _text.text.trim();
    return !_loaded || t.isEmpty ? null : t;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _next());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _markWished() async {
    final contact = widget.contact;
    if (contact == null || !mounted) return;
    await markWishedIfDue(context.read<ContactProvider>(), contact);
  }

  Future<void> _next() async {
    if (!mounted) return;
    final lang = AppLocalizations.of(context).locale.languageCode;
    // Le dépôt ne repropose jamais un message déjà montré (tant qu'il en
    // reste d'autres pour cette relation).
    final msg = await _repo.getRandomForRelation(widget.relation, widget.name,
        lang: lang);
    AnalyticsService().logBirthdayMessageGenerated(
        relation: widget.relation, messageLength: msg.length);
    if (!mounted) return;
    setState(() {
      _text.text = msg;
      _loaded = true;
    });
  }

  Future<void> _copy() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: _message!));
    await _markWished();
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text(l10n.translate('messageCopied'))));
  }

  Future<void> _whatsapp() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final code = context.read<ProfileProvider>().profile?.countryCode;
    final dial = code == null ? null : Country.tryParse(code)?.phoneCode;
    final uri = whatsappUri(_message!, phone: widget.phone, dialCode: dial);
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (ok) {
      await _markWished();
    } else {
      messenger.showSnackBar(
          SnackBar(content: Text(l10n.translate('whatsappUnavailable'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final msg = _message;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          Space.page, Space.s, Space.page, Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.translate('messageForName').replaceAll('{name}', widget.name),
            style: t.titleLarge,
          ),
          const SizedBox(height: Space.s),
          Align(
            alignment: Alignment.centerLeft,
            child: Pill(relationLabel(l10n, widget.relation),
                tone: Tone.accent),
          ),
          const SizedBox(height: Space.l),
          GlassCard(
            padding: const EdgeInsets.all(Space.l),
            child: !_loaded
                ? const SizedBox(
                    height: 96,
                    child: Center(child: CircularProgressIndicator()))
                : TextField(
                    controller: _text,
                    minLines: 3,
                    maxLines: 9,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    style: t.bodyLarge?.copyWith(height: 1.6),
                    // Le texte est posé sur la carte, sans cadre de champ.
                    decoration: InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: l10n.translate('writeYourMessage'),
                    ),
                  ),
          ),
          const SizedBox(height: Space.s),
          Text(l10n.translate('copyHelp'), style: t.bodySmall),
          const SizedBox(height: Space.l),
          FilledButton.icon(
            onPressed: msg == null ? null : _whatsapp,
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: Text(l10n.translate('sendWhatsapp')),
          ),
          const SizedBox(height: Space.s),
          if (widget.contact != null) ...[
            OutlinedButton.icon(
              onPressed: msg == null
                  ? null
                  : () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      navigator.push(MaterialPageRoute(
                          builder: (_) => SurpriseScreen(
                              contact: widget.contact!, message: msg)));
                    },
              icon: const Icon(Icons.redeem_outlined, size: 18),
              label: Text(l10n.translate('sendSurprise')),
            ),
            const SizedBox(height: Space.s),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: _compact,
                  onPressed: msg == null ? null : _copy,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(l10n.translate('copyShort')),
                ),
              ),
              const SizedBox(width: Space.s),
              Expanded(
                child: OutlinedButton.icon(
                  style: _compact,
                  onPressed: _loaded ? _next : null,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(l10n.translate('anotherMessage')),
                ),
              ),
              const SizedBox(width: Space.s),
              Expanded(
                child: OutlinedButton.icon(
                  style: _compact,
                  onPressed: msg == null
                      ? null
                      : () => showGreetingCardDialog(context,
                          name: widget.name,
                          message: msg,
                          relation: widget.relation),
                  icon: const Icon(Icons.image_outlined, size: 18),
                  label: Text(l10n.translate('makeCard')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
