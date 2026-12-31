/// Avatar 3D : un visage, une carnation, un fond.
///
/// Il voyage sous forme de code court (« curly-w.4.2 »), jamais d'image :
/// dans le profil, la fiche d'un proche et le lien d'une surprise. Les
/// images (assets/avatars, « Fluent Emoji » de Microsoft, licence MIT) sont
/// produites par web/tools/faces.mjs, pour l'app et pour le site.
class Avatar {
  final String face;

  /// 1 (claire) à 5 (foncée).
  final int tone;

  /// Indice dans [backdrops].
  final int backdrop;

  const Avatar(this.face, {this.tone = 4, this.backdrop = 0});

  /// Visages proposés, du plus simple au plus fantaisiste.
  static const faces = [
    'woman', 'man', 'person', 'curly-w', 'curly-m', 'scarf', 'beard', //
    'girl', 'boy', 'old-w', 'old-m', 'turban-w', 'turban', 'bald-w', 'bald-m',
    'blond-w', 'blond-m', 'red-w', 'red-m', 'white-w', 'white-m',
    'student-w', 'student-m', 'singer-w', 'singer-m', 'artist-w', 'artist-m',
    'cook-w', 'cook-m', 'astro-w', 'astro-m', 'hero-w', 'hero-m',
  ];
  static const tones = 5;

  /// Teintes représentatives des carnations (pastilles du sélecteur).
  static const toneColors = [
    0xFFF7D3BC, 0xFFE6B391, 0xFFC08A66, 0xFF8A5A44, 0xFF4B332C, //
  ];

  /// Fonds (haut, bas). Mêmes valeurs dans web/surprise/avatar.js.
  static const backdrops = [
    (0xFFFFD8A8, 0xFFFF9F7A), (0xFFC9D6FF, 0xFF8EA2F0), //
    (0xFFFFD3E0, 0xFFF191B0), (0xFFC8F0DC, 0xFF73CBA4),
    (0xFFFFE9A8, 0xFFF3BD4E), (0xFFE2D4FF, 0xFFA78BEA),
    (0xFFFFD0C2, 0xFFF0846A), (0xFFCDEEFA, 0xFF74BFE0),
  ];

  /// Personnages en buste : posés sur le bord du cercle.
  static const _busts = {
    'scarf', 'student-w', 'student-m', 'singer-w', 'singer-m', 'artist-w', //
    'artist-m', 'cook-w', 'cook-m', 'astro-w', 'astro-m', 'hero-w', 'hero-m',
  };
  bool get isBust => _busts.contains(face);

  String get code => '$face.$tone.$backdrop';
  String get asset => 'assets/avatars/$face.$tone.webp';

  /// null si le code est absent ou inconnu (autre version, donnée abîmée).
  static Avatar? parse(String? code) {
    final m = _code.firstMatch(code ?? '');
    if (m == null || !faces.contains(m[1])) return null;
    return Avatar(m[1]!, tone: int.parse(m[2]!), backdrop: int.parse(m[3]!));
  }

  static final _code = RegExp(r'^([a-z]+(?:-[wm])?)\.([1-5])\.([0-7])$');

  Avatar copyWith({String? face, int? tone, int? backdrop}) => Avatar(
    face ?? this.face,
    tone: tone ?? this.tone,
    backdrop: backdrop ?? this.backdrop,
  );

  // ---- Fiche d'un proche : l'avatar occupe la place de la photo.
  static const _prefix = 'avatar:';
  String get contactImage => '$_prefix$code';
  static bool isContactImage(String? image) =>
      image != null && image.startsWith(_prefix);
  static Avatar? fromContactImage(String? image) =>
      isContactImage(image) ? parse(image!.substring(_prefix.length)) : null;

  @override
  bool operator ==(Object other) => other is Avatar && other.code == code;
  @override
  int get hashCode => code.hashCode;
}
