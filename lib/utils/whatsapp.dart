/// Lien « click to chat » de WhatsApp.
///
/// Avec un numéro, la conversation s'ouvre directement ; sans numéro,
/// WhatsApp propose de choisir le destinataire. Le numéro doit être au
/// format international sans « + » : un numéro national (« 06 12… ») est
/// complété avec l'indicatif [dialCode] du pays de l'utilisateur.
Uri whatsappUri(String message, {String? phone, String? dialCode}) {
  final number = phone == null ? null : internationalDigits(phone, dialCode);
  // %20 et non « + » pour les espaces : certaines versions affichent les
  // « + » tels quels dans le message.
  return Uri.parse('https://wa.me/${number ?? ''}'
      '?text=${Uri.encodeComponent(message)}');
}

/// Pays où le premier 0 fait partie du numéro et se compose aussi depuis
/// l'étranger (plans de numérotation de l'UIT) : Bénin, Côte d'Ivoire,
/// Congo-Brazzaville, Italie, Saint-Marin. Ailleurs, il disparaît après
/// l'indicatif.
const _keepsLeadingZero = {'229', '225', '242', '39', '378'};

/// Chiffres du numéro au format international, ou null si on ne peut pas
/// le déduire (numéro national sans indicatif connu).
String? internationalDigits(String phone, String? dialCode) {
  final trimmed = phone.trim();
  var digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 6) return null;
  if (trimmed.startsWith('+')) return _modernize(digits);
  if (digits.startsWith('00')) return _modernize(digits.substring(2));
  final code = dialCode?.replaceAll(RegExp(r'\D'), '');
  if (code == null || code.isEmpty) return null;
  if (digits.startsWith('0') && !_keepsLeadingZero.contains(code)) {
    digits = digits.substring(1);
  }
  return _modernize('$code$digits');
}

/// Bénin : depuis le 30 novembre 2024, les anciens numéros à 8 chiffres
/// sont précédés de 01 (97 12 34 56 -> 01 97 12 34 56). Beaucoup de carnets
/// contiennent encore les anciens.
String _modernize(String digits) =>
    digits.startsWith('229') && digits.length == 11
        ? '22901${digits.substring(3)}'
        : digits;
