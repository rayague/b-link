import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/contact.dart';
import '../services/contact_photo_store.dart';
import '../theme/app_theme.dart';
import '../utils/avatar.dart';
import '../utils/birthday.dart';
import '../utils/birthday_labels.dart';
import '../utils/relations.dart';
import 'avatar_picker.dart';
import 'contact_avatar.dart';
import 'ui/birth_date_picker.dart';
import 'ui/components.dart';
import 'ui/glass.dart';

/// Formulaire d'un contact (ajout et modification) : photo, nom, date de
/// naissance, relation, téléphone.
class ContactForm extends StatefulWidget {
  final Contact? initial;
  final String submitLabel;

  /// Reçoit le contact saisi (avec l'id et l'uuid de [initial]).
  final Future<void> Function(Contact draft) onSubmit;

  /// Ajout rapide : le nom, la date et le lien, rien d'autre.
  final bool compact;

  const ContactForm({
    super.key,
    this.compact = false,
    this.initial,
    required this.submitLabel,
    required this.onSubmit,
  });

  @override
  State<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<ContactForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _phone =
      TextEditingController(text: widget.initial?.phone ?? '');
  late DateTime? _birth = parseBirthDate(widget.initial?.date ?? '');
  // Les anciennes versions enregistraient parfois la relation en minuscules.
  late String _relation = kRelations.firstWhere(
      (r) => r == widget.initial?.relation.toUpperCase(),
      orElse: () => 'FRIEND');
  late String? _image = widget.initial?.imageUri;
  bool _dateError = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showBirthDatePicker(context,
        initial: _birth, allowUnknownYear: true);
    if (picked != null) {
      setState(() {
        _birth = picked;
        _dateError = false;
      });
    }
  }

  /// Avatar 3D ou photo de la galerie.
  Future<void> _pickPhoto() async {
    FocusScope.of(context).unfocus();
    final l10n = AppLocalizations.of(context);
    final action = await showGlassSheet<String>(
      context,
      builder: (sheet) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.face_retouching_natural_outlined),
              title: Text(l10n.translate('chooseAvatar')),
              onTap: () => Navigator.of(sheet).pop('avatar'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l10n.translate('changePhoto')),
              onTap: () => Navigator.of(sheet).pop('photo'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    final image = action == 'photo'
        ? await ContactPhotoStore().pick()
        : (await showAvatarPicker(context,
                initial: Avatar.fromContactImage(_image)))
            ?.contactImage;
    if (image != null && mounted) setState(() => _image = image);
  }

  Future<void> _submit() async {
    final valid = _formKey.currentState!.validate();
    setState(() => _dateError = _birth == null);
    if (!valid || _birth == null) return;
    final b = _birth!;
    final phone = _phone.text.trim();
    setState(() => _saving = true);
    try {
      final name = _name.text.trim();
      final date = '${b.year.toString().padLeft(4, '0')}-'
          '${b.month.toString().padLeft(2, '0')}-'
          '${b.day.toString().padLeft(2, '0')}';
      // À partir de la fiche : les champs que ce formulaire n'affiche pas
      // (idées cadeaux, souhait envoyé) sont conservés.
      final base = widget.initial ??
          Contact(name: name, date: date, relation: _relation);
      await widget.onSubmit(base.copyWith(
        name: name,
        date: date,
        relation: _relation,
        phone: phone.isEmpty ? null : phone,
        imageUri: _image,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.compact) ...[
          Center(
            child: Stack(
              children: [
                InkWell(
                  onTap: _pickPhoto,
                  customBorder: const CircleBorder(),
                  child: ContactAvatar(
                      name: _name.text.isEmpty ? '?' : _name.text,
                      imagePath: _image,
                      animated: true,
                      size: 88),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Material(
                    color: c.primary,
                    shape: CircleBorder(side: BorderSide(color: c.surface, width: 2)),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _pickPhoto,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(Icons.photo_camera_outlined,
                            size: 16, color: c.onPrimary),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_image != null)
            Center(
              child: TextButton(
                onPressed: () => setState(() => _image = null),
                child: Text(l10n.translate(Avatar.isContactImage(_image)
                    ? 'removeAvatar'
                    : 'removePhoto')),
              ),
            ),
          const SizedBox(height: Space.l),
          ],
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}), // initiale de l'avatar
            decoration: InputDecoration(
              labelText: l10n.translate('fullName'),
              prefixIcon: const Icon(Icons.person_outline_rounded),
            ),
            validator: (v) => (v ?? '').trim().isEmpty
                ? l10n.translate('enterName')
                : null,
          ),
          const SizedBox(height: Space.m),
          PickerField(
            label: l10n.translate('birthDate'),
            icon: Icons.cake_outlined,
            value: _birth == null ? null : fullDateLabel(l10n, _birth!),
            placeholder: l10n.translate('selectDate'),
            onTap: _pickDate,
          ),
          if (_dateError)
            Padding(
              padding: const EdgeInsets.only(left: Space.l, top: Space.xs),
              child: Text(l10n.translate('selectBirthDate'),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: c.error)),
            ),
          const SizedBox(height: Space.m),
          DropdownButtonFormField<String>(
            initialValue: _relation,
            isExpanded: true,
            borderRadius: BorderRadius.circular(Radii.control),
            style: Theme.of(context).textTheme.bodyLarge,
            decoration: InputDecoration(
              labelText: l10n.translate('relation'),
              prefixIcon: const Icon(Icons.favorite_border_rounded),
            ),
            items: [
              for (final r in kRelations)
                DropdownMenuItem(value: r, child: Text(relationLabel(l10n, r))),
            ],
            onChanged: (v) => setState(() => _relation = v ?? _relation),
          ),
          if (!widget.compact) ...[
          const SizedBox(height: Space.m),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: l10n.translate('phoneOptional'),
              prefixIcon: const Icon(Icons.phone_outlined),
            ),
          ),
          ],
          const SizedBox(height: Space.xl),
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: _saving
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(widget.submitLabel),
          ),
        ],
      ),
    );
  }
}
