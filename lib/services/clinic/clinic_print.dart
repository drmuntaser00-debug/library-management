import '../../l10n/clinic_strings.dart';
import '../../models/clinic.dart';
import '../printing/receipt_layout.dart';

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

List<ReceiptLine> _header(String title, String shopName, ClinicVisit visit, DateTime now) => <ReceiptLine>[
      if (shopName.trim().isNotEmpty) ReceiptLine(shopName.trim(), bold: true, align: ReceiptAlign.center),
      ReceiptLine(title, bold: true, doubleHeight: true, align: ReceiptAlign.center),
      ReceiptLine(clt('cl_print_ticket', <String, Object>{'n': visit.ticket}), bold: true),
      ReceiptLine(clt('cl_print_patient', <String, Object>{'name': visit.patientName})),
      if ((visit.doctorName ?? '').trim().isNotEmpty)
        ReceiptLine(clt('cl_print_doctor', <String, Object>{'name': visit.doctorName!.trim()})),
      ReceiptLine(clt('cl_print_date', <String, Object>{'date': _date(now)})),
      const ReceiptLine('--------------------------------'),
    ];

/// طلب الفحوصات اللي بيتطبع في المعمل: أسماء الفحوصات بس، من غير التشخيص.
List<ReceiptLine> buildLabRequestLines({
  required ClinicVisit visit,
  required List<LabOrder> tests,
  String shopName = '',
  DateTime? now,
}) {
  final lines = _header(clt('cl_print_lab_title'), shopName, visit, now ?? DateTime.now());
  var i = 1;
  for (final t in tests) {
    lines.add(ReceiptLine('$i. ${t.testName}', bold: true));
    i++;
  }
  if (visit.resultsToDoctor) {
    lines.add(const ReceiptLine('--------------------------------'));
    lines.add(ReceiptLine(clt('cl_print_results_back'), bold: true, align: ReceiptAlign.center));
  }
  return lines;
}

/// الروشتة اللي بتتسلّم للمريض: الأدوية وطريقة الاستعمال، من غير التشخيص.
List<ReceiptLine> buildPrescriptionLines({
  required ClinicVisit visit,
  required List<PrescriptionItem> items,
  String shopName = '',
  DateTime? now,
}) {
  final lines = _header(clt('cl_print_rx_title'), shopName, visit, now ?? DateTime.now());
  lines.add(const ReceiptLine('Rx', bold: true, doubleHeight: true));
  var i = 1;
  for (final item in items) {
    lines.add(ReceiptLine('$i. ${item.drugName}', bold: true));
    final directions = item.directions;
    if (directions.isNotEmpty) lines.add(ReceiptLine('   $directions'));
    i++;
  }
  return lines;
}

/// خطاب التحويل لعيادة أو طبيب برّه: الجهة والملاحظة، من غير التشخيص.
List<ReceiptLine> buildReferralLines({
  required ClinicVisit visit,
  String shopName = '',
  DateTime? now,
}) {
  final lines = _header(clt('cl_print_referral_title'), shopName, visit, now ?? DateTime.now());
  if ((visit.referralTo ?? '').trim().isNotEmpty) {
    lines.add(ReceiptLine(clt('cl_print_referral_to', <String, Object>{'to': visit.referralTo!.trim()}), bold: true));
  }
  if ((visit.referralNote ?? '').trim().isNotEmpty) lines.add(ReceiptLine(visit.referralNote!.trim()));
  lines.add(const ReceiptLine('--------------------------------'));
  lines.add(ReceiptLine(clt('cl_print_signature')));
  return lines;
}
