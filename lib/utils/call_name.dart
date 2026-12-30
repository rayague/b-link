/// Petit nom à employer dans un message : « Léa Bernard » -> « Léa ».
///
/// Un titre familial ou de politesse fait partie du nom d'usage : « Tonton
/// Paul » et « Mme Dossou » restent entiers.
String callName(String fullName) {
  final words = fullName.trim().split(RegExp(r'\s+'));
  if (words.length < 2 || _titles.contains(_fold(words.first))) {
    return words.join(' ');
  }
  return words.first;
}

String _fold(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[.,]'), '')
    .replaceAll('è', 'e')
    .replaceAll('é', 'e')
    .replaceAll('œ', 'oe');

const _titles = {
  'tonton', 'tata', 'tantie', 'tante', 'oncle', 'papi', 'papy', 'mamie',
  'mami', 'papa', 'maman', 'pere', 'mere', 'frere', 'soeur', 'cousin',
  'cousine', 'parrain', 'marraine', 'grand', 'petit', 'petite', 'belle',
  'beau', 'le', 'la', 'les', 'mr', 'm', 'mme', 'mlle', 'monsieur', 'madame',
  'dr', 'docteur', 'me', 'maitre', 'pasteur', 'coach', 'prof', 'chef',
  'uncle', 'aunt', 'auntie', 'aunty', 'grandma', 'grandpa', 'granny', 'mom',
  'mum', 'dad', 'mother', 'father', 'brother', 'sister', 'mrs', 'ms', 'miss',
  'doctor', 'pastor', 'sir', 'big', 'little', 'the',
};

/// « de Léa », mais « d'Awa » : remplace {name} dans un texte français ou
/// anglais en respectant l'élision.
String withName(String text, String name) {
  final vowel = RegExp('^[aeiouàâäéèêëîïôöùûüœæ]', caseSensitive: false);
  if (vowel.hasMatch(name.trim())) {
    text = text.replaceAll(RegExp(r'\bde \{name\}'), "d'{name}");
  }
  return text.replaceAll('{name}', name);
}
