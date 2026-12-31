import '../utils/avatar.dart';
import '../utils/city.dart';
import '../utils/regions.dart';
import 'dart:convert';

class UserProfile {
  String? uid;
  String name;
  String? givenName;
  String? familyName;
  DateTime birthDate; // date with year, month, day
  String? birthTime; // e.g. 14:30
  String? timezone;
  String? zodiac;
  String? birthplace; // Ville de naissance
  String? birthCountry; // Pays de naissance
  String? birthCity; // Ville actuelle
  String? countryCode; // Pays de résidence, ISO 3166-1 alpha-2 (ex. "FR")
  Map<String, String>? socialLinks; // platform -> url
  String? bio;
  DateTime? lastSyncedAt;

  // Privacy settings
  bool isPublic;
  bool publicName;
  bool publicBirthDate;
  bool publicBirthTime;
  bool publicBirthPlace;
  bool publicBirthCountry;
  bool publicBirthCity;
  bool publicSocials;
  bool publicZodiac;
  bool publicCountry;
  bool hasPhoto; // photo dans Storage (profile_photos/{uid}/photo.jpg)
  bool publicPhoto; // photo visible des autres membres

  String? avatar; // code d'avatar 3D (voir utils/avatar.dart)

  String? birthDayKey; // MM-DD for indexing

  UserProfile({
    this.uid,
    required this.name,
    this.givenName,
    this.familyName,
    required this.birthDate,
    this.birthTime,
    this.timezone,
    this.zodiac,
    this.birthplace,
    this.birthCountry,
    this.birthCity,
    this.countryCode,
    this.socialLinks,
    this.bio,
    this.lastSyncedAt,
    this.isPublic = false,
    this.publicName = false,
    this.publicBirthDate = false,
    this.publicBirthTime = false,
    this.publicBirthPlace = false,
    this.publicBirthCountry = false,
    this.publicBirthCity = false,
    this.publicSocials = false,
    this.publicZodiac = false,
    this.publicCountry = false,
    this.hasPhoto = false,
    this.publicPhoto = false,
    this.avatar,
    this.birthDayKey,
  });

  // ✅ UNE SEULE méthode fromMap avec TOUS les champs
  factory UserProfile.fromMap(Map<String, dynamic> map) {
    // Helper pour conversion booléenne
    bool toBool(dynamic value) {
      if (value is bool) return value;
      if (value is int) return value == 1;
      return false;
    }

    // Une fiche publique est écrite par quelqu'un d'autre : un champ d'un
    // type inattendu est ignoré, il ne doit pas empêcher de l'ouvrir.
    String? text(String key) => map[key] is String ? map[key] as String : null;
    final links = map['socialLinks'];

    return UserProfile(
      uid: text('uid'),
      name: text('name') ?? 'Anonymous',
      givenName: text('givenName'),
      familyName: text('familyName'),
      birthDate: _parseBirthDate(map),
      birthTime: text('birthTime'),
      timezone: text('timezone'),
      zodiac: text('zodiac'),
      birthplace: text('birthplace'),
      birthCountry: text('birthCountry'),
      birthCity: text('birthCity'),
      countryCode: text('countryCode'),
      socialLinks: links is! Map
          ? null
          : {
              for (final e in links.entries)
                if (e.value is String) '${e.key}': e.value as String,
            },
      bio: text('bio'),
      lastSyncedAt: DateTime.tryParse(text('lastSyncedAt') ?? ''),
      isPublic: toBool(map['isPublic']),
      publicName: toBool(map['publicName']),
      publicBirthDate: toBool(map['publicBirthDate']),
      publicBirthTime: toBool(map['publicBirthTime']),
      publicBirthPlace: toBool(map['publicBirthPlace']),
      publicBirthCountry: toBool(map['publicBirthCountry']),
      publicBirthCity: toBool(map['publicBirthCity']),
      publicSocials: toBool(map['publicSocials']),
      publicZodiac: toBool(map['publicZodiac']),
      publicCountry: toBool(map['publicCountry']),
      hasPhoto: toBool(map['hasPhoto']),
      publicPhoto: toBool(map['publicPhoto']),
      avatar: text('avatar'),
      birthDayKey: text('birthDayKey'),
    );
  }

  /// Une projection publique peut ne pas contenir `birthDate` (date non
  /// partagée) : on reconstruit alors le jour/mois depuis `birthDayKey` avec
  /// une année neutre, qui n'est jamais affichée (publicBirthDate = false).
  static DateTime _parseBirthDate(Map<String, dynamic> map) {
    final raw = map['birthDate'];
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }
    final key = map['birthDayKey'];
    if (key is String && key.length == 5) {
      final month = int.tryParse(key.substring(0, 2));
      final day = int.tryParse(key.substring(3, 5));
      if (month != null && day != null) return DateTime(2000, month, day);
    }
    throw FormatException('Profil sans date de naissance: ${map['uid']}');
  }

  // fromJson utilise maintenant fromMap pour éviter la duplication
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile.fromMap(json);
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'name': name,
        'givenName': givenName,
        'familyName': familyName,
        'birthDate': birthDate.toIso8601String(),
        'birthTime': birthTime,
        'timezone': timezone,
        'zodiac': zodiac,
        'birthplace': birthplace,
        'birthCountry': birthCountry,
        'birthCity': birthCity,
        'countryCode': countryCode,
        'socialLinks': socialLinks,
        'bio': bio,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        'isPublic': isPublic,
        'publicName': publicName,
        'publicBirthDate': publicBirthDate,
        'publicBirthTime': publicBirthTime,
        'publicBirthPlace': publicBirthPlace,
        'publicBirthCountry': publicBirthCountry,
        'publicBirthCity': publicBirthCity,
        'publicSocials': publicSocials,
        'publicZodiac': publicZodiac,
        'publicCountry': publicCountry,
        'hasPhoto': hasPhoto,
        'publicPhoto': publicPhoto,
        'avatar': avatar,
        'birthDayKey': birthDayKey,
      };

  // Alias de toJson pour compatibilité
  Map<String, dynamic> toMap() => toJson();

  /// Âge minimum pour apparaître dans l'annuaire public (RGPD : 16 ans).
  static const int minPublicAge = 16;

  /// Le code pays n'est accepté par les règles Firestore que s'il est au
  /// format ISO 3166-1 alpha-2.
  static bool isValidCountryCode(String? code) =>
      code != null && RegExp(r'^[A-Z]{2}$').hasMatch(code);

  static String dayKeyOf(DateTime d) =>
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static int ageOn(DateTime birthDate, DateTime now) {
    var age = now.year - birthDate.year;
    if (now.month < birthDate.month ||
        (now.month == birthDate.month && now.day < birthDate.day)) {
      age--;
    }
    return age;
  }

  static bool canBePublic(DateTime birthDate) =>
      ageOn(birthDate, DateTime.now()) >= minPublicAge;

  bool get isOldEnoughToBePublic => canBePublic(birthDate);

  /// Le profil doit-il figurer dans l'annuaire `public_profiles` ?
  bool get shouldBePublished => isPublic && isOldEnoughToBePublic;

  /// Projection publique : uniquement les champs que l'utilisateur a choisi
  /// de montrer. Jamais d'email ni de champ non coché. Doit rester alignée
  /// sur la liste `hasOnly` de `firestore.rules`.
  Map<String, dynamic> toPublicJson() {
    final data = <String, dynamic>{
      'uid': uid,
      'birthDayKey': dayKeyOf(birthDate),
      'isPublic': true,
      'publicName': publicName,
      'publicBirthDate': publicBirthDate,
      'publicBirthTime': publicBirthTime,
      'publicBirthPlace': publicBirthPlace,
      'publicBirthCountry': publicBirthCountry,
      'publicBirthCity': publicBirthCity,
      'publicSocials': publicSocials,
      'publicZodiac': publicZodiac,
      'publicCountry': publicCountry,
      // Lu par storage.rules pour autoriser la lecture de la photo.
      'publicPhoto': publicPhoto && hasPhoto,
    };
    void put(bool allowed, String key, Object? value) {
      if (allowed && value != null) data[key] = value;
    }

    // Un avatar est un dessin choisi pour être vu : il suit le profil.
    put(Avatar.parse(avatar) != null, 'avatar', avatar);
    put(publicName, 'name', name);
    put(publicBirthDate, 'birthDate', birthDate.toIso8601String());
    put(publicBirthDate && publicBirthTime, 'birthTime', birthTime);
    put(publicBirthPlace, 'birthplace', birthplace);
    put(publicBirthCountry, 'birthCountry', birthCountry);
    put(publicBirthCity, 'birthCity', birthCity);
    put(publicZodiac, 'zodiac', zodiac);
    put(publicCountry && isValidCountryCode(countryCode), 'countryCode',
        countryCode);
    // Filtre par continent : seulement si le pays est montré.
    put(publicCountry && isValidCountryCode(countryCode), 'region',
        regionOf(countryCode));
    // Filtre "Ma ville" : uniquement si la ville actuelle est partagée.
    put(publicBirthCity, 'cityKey', cityKey(countryCode, birthCity));
    if (publicSocials && socialLinks != null && socialLinks!.isNotEmpty) {
      data['socialLinks'] = socialLinks;
    }
    return data;
  }

  String toEncodedJson() => json.encode(toJson());
}
