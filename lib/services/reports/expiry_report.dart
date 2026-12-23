import '../../models/models.dart';

/// صف في تقرير الصلاحية: الدفعة مع عدد الأيام المتبقية وهل انتهت.
class ExpiryRow {
  const ExpiryRow({
    required this.batch,
    required this.daysLeft,
    required this.expired,
  });

  final ProductBatch batch;
  final int daysLeft;
  final bool expired;
}

/// قائمة الدفعات التي بها رصيد وانتهت أو ستنتهي خلال [withinDays]، مرتبة بالأقرب.
List<ExpiryRow> buildExpiryReport(
  List<ProductBatch> batches, {
  int withinDays = 60,
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final today = DateTime(reference.year, reference.month, reference.day);
  final rows = <ExpiryRow>[];
  for (final batch in batches) {
    if (batch.quantity <= 0) continue;
    final expiry = batch.expiryDate;
    if (expiry == null) continue;
    final end = DateTime(expiry.year, expiry.month, expiry.day);
    final daysLeft = end.difference(today).inDays;
    if (daysLeft > withinDays) continue;
    rows.add(ExpiryRow(batch: batch, daysLeft: daysLeft, expired: daysLeft < 0));
  }
  rows.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
  return rows;
}
