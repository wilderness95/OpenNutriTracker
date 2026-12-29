const _folded = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ă': 'a', //
  'ą': 'a', 'æ': 'ae', 'ç': 'c', 'č': 'c', 'ć': 'c', 'ď': 'd', 'đ': 'd',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ě': 'e', 'ę': 'e', 'í': 'i',
  'ì': 'i', 'î': 'i', 'ï': 'i', 'ľ': 'l', 'ĺ': 'l', 'ł': 'l', 'ñ': 'n',
  'ň': 'n', 'ń': 'n', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
  'ő': 'o', 'ø': 'o', 'œ': 'oe', 'ř': 'r', 'ŕ': 'r', 'š': 's', 'ś': 's',
  'ș': 's', 'ş': 's', 'ß': 'ss', 'ť': 't', 'ț': 't', 'ţ': 't', 'ú': 'u',
  'ù': 'u', 'û': 'u', 'ü': 'u', 'ű': 'u', 'ů': 'u', 'ý': 'y', 'ž': 'z',
  'ź': 'z', 'ż': 'z',
};

final _accented = RegExp('[${_folded.keys.join()}]');

/// [text] in lower case and without accents, so that "tejfol" finds "Tejföl".
String foldAccents(String text) => text.toLowerCase().replaceAllMapped(
  _accented,
  (match) => _folded[match[0]]!,
);
