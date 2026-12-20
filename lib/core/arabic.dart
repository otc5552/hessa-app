/// Client-side mirror of the database's app.normalize_ar(): the same folding so
/// what the user types is compared the same way the server compares it, and the
/// query is sent already folded.
String normalizeArabic(String input) {
  var s = input;
  // diacritics, Quranic marks and tatweel
  s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
  const from = 'أإآٱىةؤئ';
  const to = 'اااايهوي';
  final buf = StringBuffer();
  for (final rune in s.runes) {
    final ch = String.fromCharCode(rune);
    final i = from.indexOf(ch);
    buf.write(i == -1 ? ch : to[i]);
  }
  s = buf.toString().toLowerCase();
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  return s.trim();
}
