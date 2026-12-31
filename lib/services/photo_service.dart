import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Photos de profil (Firebase Storage, voir storage.rules).
///
/// Les photos sont lues octet par octet via le SDK, jamais par une URL de
/// téléchargement : ces URL contournent les règles et resteraient valides
/// après qu'une photo a cessé d'être partagée.
class PhotoService {
  static final PhotoService _instance = PhotoService._internal();
  factory PhotoService() => _instance;
  PhotoService._internal();

  /// Taille max côté (px) et qualité JPEG : environ 30 à 80 Ko par photo.
  static const int maxSide = 512;
  static const int quality = 75;
  static const int _maxBytes = 1024 * 1024; // storage.rules : < 1 Mo

  static const int _maxCached = 200;

  /// Photos déjà lues (null : pas de photo, ou pas partagée), les plus
  /// récentes en dernier.
  final Map<String, Uint8List?> _cache = {};

  /// Change quand l'utilisateur ajoute, remplace ou retire sa photo : les
  /// avatars affichés se mettent à jour.
  final ValueNotifier<int> changes = ValueNotifier(0);

  void _remember(String uid, Uint8List? bytes) {
    _cache.remove(uid);
    _cache[uid] = bytes;
    if (_cache.length > _maxCached) _cache.remove(_cache.keys.first);
  }

  static String pathFor(String uid) => 'profile_photos/$uid/photo.jpg';

  Reference _ref(String uid) => FirebaseStorage.instance.ref(pathFor(uid));

  /// Choisit une photo dans la galerie, la réduit et l'envoie. Retourne
  /// false si l'utilisateur a annulé.
  Future<bool> pickAndUpload() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Utilisateur non connecté');
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: maxSide.toDouble(),
      maxHeight: maxSide.toDouble(),
      imageQuality: quality,
    );
    if (picked == null) return false;
    final bytes = await picked.readAsBytes();
    if (bytes.length >= _maxBytes) {
      throw StateError('Photo trop lourde (${bytes.length} octets)');
    }
    await _ref(uid).putData(
        bytes, SettableMetadata(contentType: contentTypeFor(picked.name)));
    _remember(uid, bytes);
    changes.value++;
    return true;
  }

  @visibleForTesting
  static String contentTypeFor(String fileName) {
    final name = fileName.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  /// Supprime la photo de l'utilisateur connecté (absente : sans erreur).
  Future<void> deleteMine() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await _ref(uid).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
    _remember(uid, null);
    changes.value++;
  }

  /// Octets de la photo de [uid], ou null si absente ou non partagée.
  Future<Uint8List?> bytesFor(String uid) async {
    if (_cache.containsKey(uid)) return _cache[uid];
    try {
      final data = await _ref(uid).getData(_maxBytes);
      _remember(uid, data);
      return data;
    } on FirebaseException catch (e) {
      // Pas de photo, ou plus partagée : on affiche l'initiale, et on s'en
      // souvient. Une coupure de réseau, elle, sera réessayée.
      if (e.code == 'object-not-found' || e.code == 'unauthorized') {
        _remember(uid, null);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Oublie le cache (déconnexion : le compte suivant ne doit pas en hériter).
  void clearCache() => _cache.clear();
}
