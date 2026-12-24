import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/sync/sync_rate_limiter.dart';

void main() {
  test('allows up to the limit then blocks with a retry delay', () {
    final limiter =
        SlidingWindowRateLimiter(maxRequests: 3, window: const Duration(minutes: 1));
    final at = DateTime(2026, 12, 24, 10);
    expect(limiter.check('dev-a', now: at).allowed, isTrue);
    expect(limiter.check('dev-a', now: at).allowed, isTrue);
    expect(limiter.check('dev-a', now: at).allowed, isTrue);
    final blocked = limiter.check('dev-a', now: at);
    expect(blocked.allowed, isFalse);
    expect(blocked.retryAfterSeconds, greaterThan(0));
    expect(limiter.check('dev-b', now: at).allowed, isTrue);
  });

  test('window slides so old hits free capacity', () {
    final limiter =
        SlidingWindowRateLimiter(maxRequests: 2, window: const Duration(minutes: 1));
    final at = DateTime(2026, 12, 24, 10);
    limiter.check('k', now: at);
    limiter.check('k', now: at);
    expect(limiter.check('k', now: at).allowed, isFalse);
    final later = at.add(const Duration(minutes: 2));
    expect(limiter.check('k', now: later).allowed, isTrue);
    expect(limiter.count('k', now: later), 1);
  });

  test('reset clears counters', () {
    final limiter =
        SlidingWindowRateLimiter(maxRequests: 1, window: const Duration(minutes: 1));
    limiter.check('k');
    expect(limiter.check('k').allowed, isFalse);
    limiter.reset();
    expect(limiter.check('k').allowed, isTrue);
  });
}
