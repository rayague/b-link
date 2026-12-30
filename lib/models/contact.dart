import 'dart:math';

/// Un proche dont on fête l'anniversaire.
class Contact {
  /// ID SQLite local : clé de la base et des IDs de notification.
  final int? id;

  /// Identifiant stable entre appareils : ID du document Firestore. Les
  /// contacts créés avant son introduction reçoivent leur ancien ID local
  /// ("1", "2"...), qui était aussi leur ID Firestore.
  final String? uuid;

  final String name;
  final String date; // ISO 8601
  final String relation;
  final String? imageUri;
  final String? phone;

  /// Idées cadeaux et petites notes (privées, jamais dans une notification).
  final String? notes;

  /// Année du dernier anniversaire souhaité (évite les doublons et les
  /// relances inutiles).
  final int? wishedYear;

  /// Dernière modification (ms depuis l'epoch). Entre deux appareils, la
  /// version la plus récente l'emporte. 0 : fiche d'avant ce suivi.
  final int updatedAt;

  Contact(
      {this.id,
      this.uuid,
      required this.name,
      required this.date,
      required this.relation,
      this.imageUri,
      this.phone,
      this.notes,
      this.wishedYear,
      this.updatedAt = 0});

  static const _keep = Object();

  /// Copie ; les champs effaçables ([imageUri], [phone], [notes],
  /// [wishedYear]) acceptent null pour être vidés.
  Contact copyWith({
    int? id,
    String? uuid,
    String? name,
    String? date,
    String? relation,
    Object? imageUri = _keep,
    Object? phone = _keep,
    Object? notes = _keep,
    Object? wishedYear = _keep,
    int? updatedAt,
  }) =>
      Contact(
        id: id ?? this.id,
        uuid: uuid ?? this.uuid,
        name: name ?? this.name,
        date: date ?? this.date,
        relation: relation ?? this.relation,
        imageUri:
            identical(imageUri, _keep) ? this.imageUri : imageUri as String?,
        phone: identical(phone, _keep) ? this.phone : phone as String?,
        notes: identical(notes, _keep) ? this.notes : notes as String?,
        wishedYear:
            identical(wishedYear, _keep) ? this.wishedYear : wishedYear as int?,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'uuid': uuid,
      'name': name,
      'date': date,
      'relation': relation,
      'imageUri': imageUri,
      'phone': phone,
      'notes': notes,
      'wishedYear': wishedYear,
      'updatedAt': updatedAt,
    };
  }

  // Alias pour Firebase
  Map<String, dynamic> toJson() => toMap();

  factory Contact.fromMap(Map<String, dynamic> map) {
    return Contact(
      id: map['id'] as int?,
      uuid: map['uuid'] as String?,
      name: map['name'] as String? ?? '',
      date: map['date'] as String? ?? '',
      relation: map['relation'] as String? ?? '',
      imageUri: map['imageUri'] as String?,
      phone: map['phone'] as String?,
      notes: map['notes'] as String?,
      wishedYear: (map['wishedYear'] as num?)?.toInt(),
      updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  // Alias pour Firebase
  factory Contact.fromJson(Map<String, dynamic> json) => Contact.fromMap(json);

  static final Random _random = Random.secure();

  /// UUID v4 (RFC 4122) aléatoire.
  static String newUuid() {
    final b = List<int>.generate(16, (_) => _random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40; // version 4
    b[8] = (b[8] & 0x3f) | 0x80; // variante RFC 4122
    String hex(int from, int to) => b
        .sublist(from, to)
        .map((x) => x.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }
}
