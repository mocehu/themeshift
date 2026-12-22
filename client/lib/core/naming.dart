/// Portable naming rules mirroring the Python toolkit.
library;

final RegExp _wordRune = RegExp(r'^[\p{L}\p{N}_]$', unicode: true);
final RegExp _asciiWordRune = RegExp(r'^[A-Za-z0-9_]$');
final RegExp _reserved = RegExp(
  r'^(?:CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])(?:\.|$)',
  caseSensitive: false,
);

/// Filesystem-safe slug avoiding Windows device names.
///
/// CJK and other Unicode letters are retained by default to mirror the Python
/// toolkit's naming rules. Pass [asciiOnly] to keep only ASCII letters, digits,
/// `.`, `-` and `_`; exported file names use that mode.
String slugify(
  String? text, {
  String fallback = 'theme',
  bool asciiOnly = false,
}) {
  final input = (text ?? '').trim();
  final buffer = StringBuffer();
  var pendingUnderscore = false;
  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    final allowed =
        rune == 0x2E || // .
        rune == 0x2D || // -
        (asciiOnly ? _asciiWordRune.hasMatch(char) : _wordRune.hasMatch(char));
    if (allowed) {
      if (pendingUnderscore && buffer.isNotEmpty) buffer.write('_');
      pendingUnderscore = false;
      buffer.write(char);
    } else {
      pendingUnderscore = true;
    }
  }
  var cleaned = buffer.toString();
  cleaned = cleaned.replaceFirst(RegExp(r'^[._-]+'), '');
  cleaned = cleaned.replaceFirst(RegExp(r'[._-]+$'), '');
  if (cleaned.isEmpty) cleaned = fallback;
  return _reserved.hasMatch(cleaned) ? '_$cleaned' : cleaned;
}

/// Rejects traversal, Windows streams/devices and cross-OS aliases.
bool isSafeComponent(String name) {
  if (name.isEmpty || name.startsWith('..') || name.length > 240) return false;
  if (name == '.' || name == '..') return false;
  if (name.endsWith('.') || name.endsWith(' ')) return false;
  if (_reserved.hasMatch(name)) return false;
  for (final codeUnit in name.codeUnits) {
    if (codeUnit < 32) return false;
    if ('/\\:\u0000<>"|?*'.codeUnits.contains(codeUnit)) return false;
  }
  return true;
}

String truncateRunes(String text, int maximum) {
  if (text.length <= maximum) return text;
  final runes = text.runes;
  if (runes.length <= maximum) return text;
  return String.fromCharCodes(runes.take(maximum));
}
