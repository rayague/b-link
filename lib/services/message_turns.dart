/// Où en est ce compte dans les messages déjà proposés : un numéro par
/// message, et un par relation. Gardé sur l'appareil et dans le profil privé
/// du compte, pour ne pas recommencer sur un nouveau téléphone.
abstract class MessageTurnsRemote {
  String? get account;
  Future<Map<String, int>> load();
  Future<void> save(Map<String, int> turns);
}
