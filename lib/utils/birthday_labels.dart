import 'package:flutter/material.dart' show BuildContext, TimeOfDay;
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'birthday.dart';

/// Libellés d'anniversaire partagés par les écrans.

/// « Aujourd'hui », « Demain », « Dans 12 j ».
String countdownLabel(AppLocalizations l10n, int days) {
  if (days == 0) return l10n.translate('todayShort');
  if (days == 1) return l10n.translate('tomorrow');
  return l10n.translate('inDaysCompact').replaceAll('{count}', '$days');
}

/// « 14 mars » / « March 14 ».
String dayMonthLabel(AppLocalizations l10n, DateTime date) =>
    DateFormat.MMMMd(l10n.locale.languageCode).format(date);

/// « 14 mars 1990 » / « March 14, 1990 » (sans l'année si elle est
/// inconnue).
String fullDateLabel(AppLocalizations l10n, DateTime date) => hasBirthYear(date)
    ? DateFormat.yMMMMd(l10n.locale.languageCode).format(date)
    : dayMonthLabel(l10n, date);

/// Heure enregistrée (« 07:45 ») à la façon de la langue et du téléphone :
/// « 07:45 » ou « 7:45 AM ».
String timeLabel(BuildContext context, String hhmm) {
  final parts = hhmm.split(':').map(int.tryParse).toList();
  if (parts.length < 2 || parts[0] == null || parts[1] == null) return hhmm;
  return TimeOfDay(hour: parts[0]!, minute: parts[1]!).format(context);
}

/// Âge atteint au prochain anniversaire (null si la date est dans le futur
/// ou si l'année est inconnue).
int? ageAtNextBirthday(DateTime birth, DateTime now) {
  if (!hasBirthYear(birth)) return null;
  final next = nextBirthday(birth, now);
  final age = next.year - birth.year;
  return age > 0 && age < 130 ? age : null;
}
