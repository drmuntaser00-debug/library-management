import 'arabic_text.dart';

/// درجة تشابه (0..100) بين نص الاستعلام ونص الهدف بعد التطبيع.
int fuzzyScore(String query, String target) {
  final q = normalizeArabic(query);
  final t = normalizeArabic(target);
  if (q.isEmpty || t.isEmpty) return 0;
  if (q == t) return 100;
  if (t.startsWith(q)) return 92;
  if (t.contains(q)) return 84;
  final words = q.split(' ').where((w) => w.isNotEmpty).toList();
  if (words.length > 1 && words.every((w) => t.contains(w))) return 78;
  final distance = editDistance(q, t);
  final longest = q.length > t.length ? q.length : t.length;
  final similarity = ((longest - distance) / longest) * 100;
  return similarity.clamp(0, 75).round();
}

bool fuzzyMatches(String query, String target, {int threshold = 55}) =>
    fuzzyScore(query, target) >= threshold;

/// مسافة ليڤنشتاين (تعديل واحد = حذف أو إضافة أو استبدال).
int editDistance(String a, String b) {
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var previous = List<int>.generate(b.length + 1, (i) => i);
  var current = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    current[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      final deletion = previous[j] + 1;
      final insertion = current[j - 1] + 1;
      final substitution = previous[j - 1] + cost;
      var best = deletion < insertion ? deletion : insertion;
      if (substitution < best) best = substitution;
      current[j] = best;
    }
    final swap = previous;
    previous = current;
    current = swap;
  }
  return previous[b.length];
}

/// فلترة قائمة بالبحث الضبابي مع ترتيب حسب الأفضلية.
List<T> filterByFuzzy<T>(
  List<T> items,
  String query,
  String Function(T item) textOf, {
  int threshold = 40,
}) {
  if (query.trim().isEmpty) return List<T>.from(items);
  final scored = <_Scored<T>>[];
  for (final item in items) {
    final score = fuzzyScore(query, textOf(item));
    if (score >= threshold) scored.add(_Scored<T>(item, score));
  }
  scored.sort((a, b) => b.score.compareTo(a.score));
  return scored.map((e) => e.item).toList();
}

/// اسم بديل متوافق مع الشاشات التي تستدعي filtetByFuzzy بالخطأ الإملائي.
List<T> filtetByFuzzy<T>(
  List<T> items,
  String query,
  String Function(T item) textOf, {
  int threshold = 40,
}) =>
    filterByFuzzy<T>(items, query, textOf, threshold: threshold);

class _Scored<T> {
  _Scored(this.item, this.score);
  final T item;
  final int score;
}
