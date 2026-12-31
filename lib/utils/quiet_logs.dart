import 'package:flutter/foundation.dart';

/// Dans l'app publiée, rien n'est écrit dans le journal du téléphone : les
/// messages d'erreur peuvent contenir des noms de documents ou des adresses
/// de serveur. À appeler au début de chaque point d'entrée.
void silenceLogsInRelease() {
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
}
