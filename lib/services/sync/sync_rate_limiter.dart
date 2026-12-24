/// نتيجة فحص حد المعدل (Rate Limit).
class RateLimitDecision {
  const RateLimitDecision({required this.allowed, this.retryAfterSeconds = 0});

  final bool allowed;
  final int retryAfterSeconds;
}

/// حد معدل بسيط بنافذة زمنية منزلقة لكل مفتاح (جهاز / عنوان IP).
/// نقي وخالٍ من أي اعتماديات لسهولة اختباره.
class SlidingWindowRateLimiter {
  SlidingWindowRateLimiter({
    required this.maxRequests,
    required this.window,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int maxRequests;
  final Duration window;
  final DateTime Function() _clock;
  final Map<String, List<DateTime>> _hits = <String, List<DateTime>>{};

  RateLimitDecision check(String key, {DateTime? now, bool record = true}) {
    final at = now ?? _clock();
    final cutoff = at.subtract(window);
    final list = _hits.putIfAbsent(key, () => <DateTime>[]);
    list.removeWhere((t) => !t.isAfter(cutoff));
    if (list.length >= maxRequests) {
      final oldest = list.isEmpty ? at : list.first;
      final retry = oldest.add(window).difference(at);
      final seconds = retry.inSeconds < 1 ? 1 : retry.inSeconds;
      return RateLimitDecision(allowed: false, retryAfterSeconds: seconds);
    }
    if (record) list.add(at);
    return const RateLimitDecision(allowed: true);
  }

  int count(String key, {DateTime? now}) {
    final at = now ?? _clock();
    final cutoff = at.subtract(window);
    final list = _hits[key];
    if (list == null) return 0;
    list.removeWhere((t) => !t.isAfter(cutoff));
    return list.length;
  }

  void reset([String? key]) {
    if (key == null) {
      _hits.clear();
    } else {
      _hits.remove(key);
    }
  }
}
