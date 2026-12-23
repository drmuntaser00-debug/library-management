import '../../models/models.dart';

/// سطر في كشف حساب عميل (مدين/دائن).
class StatementLine {
  const StatementLine({
    required this.date,
    required this.label,
    required this.debit,
    required this.credit,
  });

  final DateTime date;
  final String label;
  final double debit;
  final double credit;
}

/// كشف حساب مشترك: كل الفواتير والمدفوعات مرتبة بالتاريخ مع الرصيد الختامي.
class CustomerStatement {
  const CustomerStatement({
    required this.subscriber,
    required this.lines,
    required this.totalDebit,
    required this.totalCredit,
  });

  final Subscriber subscriber;
  final List<StatementLine> lines;
  final double totalDebit;
  final double totalCredit;

  double get closingBalance => totalDebit - totalCredit;

  bool get isEmpty => lines.isEmpty;
}

/// بناء كشف حساب من فواتير المشترك وقيود دفتر الديون.
///
/// - كل فاتورة: مدين بإجماليها، ودائن بما تم سداده منها.
/// - أي قيد دين يدوي بدون فاتورة (type=charge و saleId=null): مدين بالمبلغ.
/// - أي دفعة دين أو مسح دين (type=payment/clear): دائن بالمبلغ.
/// - قيود "charge" المرتبطة بفاتورة تُتجاهل لأن الفاتورة نفسها مسجلة كمدين.
CustomerStatement buildCustomerStatement({
  required Subscriber subscriber,
  List<Sale> sales = const <Sale>[],
  List<DebtEntry> debtEntries = const <DebtEntry>[],
}) {
  final lines = <StatementLine>[];
  final subscriberId = subscriber.id;

  for (final sale in sales) {
    if (subscriberId != null && sale.subscriberId != subscriberId) continue;
    if (subscriberId == null && sale.subscriberId != null) continue;
    lines.add(
      StatementLine(
        date: sale.saleDate,
        label: sale.invoiceNumber,
        debit: sale.totalAmount,
        credit: sale.paidAmount,
      ),
    );
  }

  for (final entry in debtEntries) {
    if (entry.subscriberId != subscriberId && subscriberId != null) continue;
    switch (entry.type) {
      case 'payment':
      case 'clear':
        lines.add(
          StatementLine(
            date: entry.createdAt,
            label: entry.notes ?? entry.type,
            debit: 0,
            credit: entry.amount,
          ),
        );
        break;
      case 'charge':
        if (entry.saleId == null) {
          lines.add(
            StatementLine(
              date: entry.createdAt,
              label: entry.notes ?? entry.type,
              debit: entry.amount,
              credit: 0,
            ),
          );
        }
        break;
      case 'adjustment':
        lines.add(
          StatementLine(
            date: entry.createdAt,
            label: entry.notes ?? entry.type,
            debit: 0,
            credit: entry.amount,
          ),
        );
        break;
      default:
        break;
    }
  }

  lines.sort((a, b) => a.date.compareTo(b.date));
  var totalDebit = 0.0;
  var totalCredit = 0.0;
  for (final line in lines) {
    totalDebit += line.debit;
    totalCredit += line.credit;
  }
  return CustomerStatement(
    subscriber: subscriber,
    lines: lines,
    totalDebit: totalDebit,
    totalCredit: totalCredit,
  );
}
