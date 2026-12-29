final _marks = RegExp('[\u0610-\u061A\u064B-\u065F\u0670\u0640]');

/// Normalise l'arabe pour la recherche et la comparaison
/// (sans tachkil, alif/hamza/ya/ta marbouta unifiés).
String normalizeAr(String s) => s
    .replaceAll(_marks, '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ؤ', 'و')
    .replaceAll('ئ', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim()
    .toLowerCase();

int compareAr(String a, String b) => normalizeAr(a).compareTo(normalizeAr(b));

bool containsAr(String haystack, String needle) =>
    normalizeAr(haystack).contains(normalizeAr(needle));

/// 95 -> 01:35 ; les valeurs négatives (dépassement) sont préfixées par +.
String mmss(int seconds) {
  final n = seconds.abs();
  final v = '${(n ~/ 60).toString().padLeft(2, '0')}:${(n % 60).toString().padLeft(2, '0')}';
  return seconds < 0 ? '+$v' : v;
}

String dateStr(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
