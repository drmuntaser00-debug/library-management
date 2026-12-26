import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/data_exception.dart';
import '../../data/repositories/clinic_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/clinic_strings.dart';
import '../../models/clinic.dart';
import '../../models/product.dart';
import '../../services/clinic/clinic_print.dart';
import '../../services/printing/printer_messages.dart';
import '../../services/printing/printer_service.dart';
import '../../services/printing/receipt_layout.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/payment_method_dialog.dart';
import '../../widgets/surface_card.dart';
import 'clinic_screen.dart';
import 'clinic_setup_screens.dart';

double? _num(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

Future<String> _shopName(BuildContext context) =>
    context.read<SettingsRepository>().getString('app_name', fallback: context.s.t('app_name'));

/// يطبع في قسم ويعرض الخطأ لو حصل. بيرجع true لو اتطبع.
Future<bool> printAtStation(BuildContext context, String station, Future<List<ReceiptLine>> Function(String shop) build) async {
  final printer = context.read<PrinterService>();
  final strings = context.s;
  final shop = await _shopName(context);
  final lines = await build(shop);
  if (!context.mounted) return false;
  final error = await printer.printLinesAt(station, lines);
  if (error != null && context.mounted) {
    showAppSnackBar(
      context,
      clt('cl_print_failed', <String, Object>{'error': printerMessage(strings, error) ?? error}),
      type: AppSnackType.warning,
    );
  }
  return error == null;
}

Future<void> printLabRequest(BuildContext context, ClinicRepository repo, int visitId) async {
  final visit = await repo.getVisit(visitId);
  if (visit == null || !context.mounted) return;
  final tests = await repo.labOrders(visitId);
  if (tests.isEmpty || !context.mounted) return;
  final ok = await printAtStation(context, 'lab', (shop) async => buildLabRequestLines(visit: visit, tests: tests, shopName: shop));
  if (ok) await repo.markLabPrinted(visitId);
}

Future<void> printPrescription(BuildContext context, ClinicRepository repo, int visitId, {String station = 'pharmacy'}) async {
  final visit = await repo.getVisit(visitId);
  if (visit == null || !context.mounted) return;
  final items = await repo.prescription(visitId);
  if (items.isEmpty || !context.mounted) return;
  await printAtStation(context, station, (shop) async => buildPrescriptionLines(visit: visit, items: items, shopName: shop));
}

Widget _section(BuildContext context, String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            ...children,
          ],
        ),
      ),
    );

// ---------------- كشف الطبيب ----------------

class _DrugRow {
  _DrugRow({PrescriptionItem? from})
      : id = from?.id,
        productId = from?.productId,
        dispensed = from?.dispensedQty ?? 0,
        name = TextEditingController(text: from?.drugName ?? ''),
        dose = TextEditingController(text: from?.dose ?? ''),
        frequency = TextEditingController(text: from?.frequency ?? ''),
        duration = TextEditingController(text: from?.duration ?? ''),
        qty = TextEditingController(text: from == null ? '1' : Formatters.number(from.quantity));

  final int? id;
  int? productId;
  final double dispensed;
  final TextEditingController name;
  final TextEditingController dose;
  final TextEditingController frequency;
  final TextEditingController duration;
  final TextEditingController qty;

  bool get locked => dispensed > 0;

  PrescriptionItem toItem() => PrescriptionItem(
        id: id,
        productId: productId,
        drugName: name.text.trim(),
        dose: dose.text,
        frequency: frequency.text,
        duration: duration.text,
        quantity: _num(qty.text) ?? 1,
        dispensedQty: dispensed,
      );

  void dispose() {
    for (final c in <TextEditingController>[name, dose, frequency, duration, qty]) {
      c.dispose();
    }
  }
}

class _TestRow {
  _TestRow() : name = TextEditingController(), price = TextEditingController();

  int? productId;
  final TextEditingController name;
  final TextEditingController price;

  LabOrder toOrder() => LabOrder(productId: productId, testName: name.text.trim(), price: _num(price.text) ?? 0);

  void dispose() {
    name.dispose();
    price.dispose();
  }
}

/// كشف الطبيب: الملف الطبي والروشتة والفحوصات، وإنهاء الكشف بينادي على اللي بعده.
class ConsultScreen extends StatefulWidget {
  const ConsultScreen({super.key, required this.visitId, this.doctorId, this.doctorName});

  final int visitId;
  final int? doctorId;
  final String? doctorName;

  @override
  State<ConsultScreen> createState() => _ConsultScreenState();
}

class _ConsultScreenState extends State<ConsultScreen> {
  late final ClinicRepository _repo = clinicRepoOf(context);
  ClinicVisit? _visit;
  List<LabOrder> _previousTests = const <LabOrder>[];
  List<PatientVisitHistory> _history = const <PatientVisitHistory>[];
  List<Product> _products = const <Product>[];
  final TextEditingController _complaint = TextEditingController();
  final TextEditingController _vitals = TextEditingController();
  final TextEditingController _diagnosis = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final List<_DrugRow> _drugs = <_DrugRow>[];
  final List<_TestRow> _tests = <_TestRow>[];
  bool _resultsToDoctor = true;
  bool _busy = false;

  /// وجهة المريض بعد الكشف (ClinicDisposition).
  String _disposition = ClinicDisposition.pharmacy;
  final TextEditingController _externalLab = TextEditingController();
  final TextEditingController _referralTo = TextEditingController();
  final TextEditingController _referralNote = TextEditingController();
  final TextEditingController _bed = TextEditingController();
  final TextEditingController _bedRate = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_complaint, _vitals, _diagnosis, _notes, _externalLab, _referralTo, _referralNote, _bed, _bedRate]) {
      c.dispose();
    }
    for (final r in _drugs) {
      r.dispose();
    }
    for (final r in _tests) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final visit = await _repo.getVisit(widget.visitId);
    if (visit == null || !mounted) return;
    final record = await _repo.record(widget.visitId);
    final items = await _repo.prescription(widget.visitId);
    final tests = await _repo.labOrders(widget.visitId);
    final history = await _repo.patientHistory(subscriberId: visit.subscriberId, phone: visit.patientPhone, name: visit.patientName, limit: 10);
    if (!mounted) return;
    final products = await context.read<ProductRepository>().list(branchId: context.read<BranchState>().currentBranchId);
    if (!mounted) return;
    setState(() {
      _visit = visit;
      _complaint.text = record?.complaint ?? '';
      _vitals.text = record?.vitals ?? '';
      _diagnosis.text = record?.diagnosis ?? '';
      _notes.text = record?.notes ?? '';
      _drugs.addAll(items.map((i) => _DrugRow(from: i)));
      _previousTests = tests;
      _history = history.where((h) => h.visit.id != widget.visitId).toList();
      _products = products;
    });
  }

  Widget _productField({required TextEditingController controller, required String label, required bool services, required void Function(Product) onPick, bool enabled = true}) {
    return Autocomplete<Product>(
      displayStringForOption: (p) => p.name,
      initialValue: TextEditingValue(text: controller.text),
      optionsBuilder: (value) {
        final term = value.text.trim().toLowerCase();
        if (term.isEmpty) return const <Product>[];
        return _products
            .where((p) => p.isService == services && (p.name.toLowerCase().contains(term) || (p.genericName ?? '').toLowerCase().contains(term)))
            .take(8);
      },
      onSelected: onPick,
      fieldViewBuilder: (context, ctl, focus, onSubmit) {
        if (ctl.text != controller.text && controller.text.isNotEmpty && ctl.text.isEmpty) ctl.text = controller.text;
        return TextField(
          controller: ctl,
          focusNode: focus,
          enabled: enabled,
          decoration: InputDecoration(labelText: label),
          onChanged: (v) => controller.text = v,
        );
      },
    );
  }

  Future<void> _finish() async {
    final visit = _visit;
    if (visit == null || _busy) return;
    setState(() => _busy = true);
    try {
      final newTests = _tests.where((t) => t.name.text.trim().isNotEmpty).map((t) => t.toOrder()).toList();
      var disposition = _disposition;
      if (newTests.isNotEmpty && disposition == ClinicDisposition.pharmacy) disposition = ClinicDisposition.lab;
      final next = await _repo.finishConsult(
        widget.visitId,
        complaint: _complaint.text,
        vitals: _vitals.text,
        diagnosis: _diagnosis.text,
        notes: _notes.text,
        prescription: _drugs.where((d) => d.name.text.trim().isNotEmpty).map((d) => d.toItem()).toList(),
        newTests: newTests,
        resultsToDoctor: _resultsToDoctor,
        doctorId: widget.doctorId,
        doctorName: widget.doctorName,
        disposition: disposition,
        externalLab: _externalLab.text,
        referralTo: _referralTo.text,
        referralNote: _referralNote.text,
        bedLabel: _bed.text,
        bedRate: _num(_bedRate.text) ?? 0,
      );
      if (!mounted) return;
      switch (disposition) {
        case ClinicDisposition.lab:
          await printLabRequest(context, _repo, widget.visitId);
          if (!mounted) return;
          showAppSnackBar(context, clt('cl_finished_lab'), type: AppSnackType.success);
        case ClinicDisposition.externalLab:
          // الطلب بيتطبع عند الطبيب عشان المريض ياخده للمعمل الخارجي.
          final visit = await _repo.getVisit(widget.visitId);
          final tests = await _repo.labOrders(widget.visitId);
          if (!mounted || visit == null) return;
          await printAtStation(context, 'doctor', (shop) async => buildLabRequestLines(visit: visit, tests: tests, shopName: shop));
          if (!mounted) return;
          showAppSnackBar(context, clt('cl_finished_external'), type: AppSnackType.success);
        case ClinicDisposition.referral:
          final visit = await _repo.getVisit(widget.visitId);
          if (!mounted || visit == null) return;
          await printAtStation(context, 'doctor', (shop) async => buildReferralLines(visit: visit, shopName: shop));
          if (!mounted) return;
          showAppSnackBar(context, clt('cl_finished_referral'), type: AppSnackType.success);
        case ClinicDisposition.admission:
          showAppSnackBar(context, clt('cl_finished_admission'), type: AppSnackType.success);
        default:
          showAppSnackBar(context, clt('cl_finished_pharmacy'), type: AppSnackType.success);
      }
      if (next != null && mounted) {
        showAppSnackBar(context, clt('cl_next_called', <String, Object>{'n': next.ticket}), type: AppSnackType.info);
      }
      if (mounted) Navigator.of(context).pop();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visit = _visit;
    final theme = Theme.of(context);
    final hasNewTests = _tests.any((t) => t.name.text.trim().isNotEmpty);
    return AppPage(
      title: visit == null ? clt('cl_consult') : '${clt('cl_ticket', <String, Object>{'n': visit.ticket})} · ${visit.patientName}',
      actions: <Widget>[
        IconButton(
          tooltip: clt('cl_print_prescription'),
          icon: const Icon(Icons.print_outlined),
          onPressed: visit == null ? null : () => printPrescription(context, _repo, widget.visitId, station: 'doctor'),
        ),
      ],
      body: visit == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                if (_previousTests.isNotEmpty)
                  _section(context, clt('cl_lab_results'), <Widget>[
                    for (final t in _previousTests)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(t.testName),
                        subtitle: Text(t.result ?? '-'),
                      ),
                  ]),
                _section(context, clt('cl_consult'), <Widget>[
                  TextField(controller: _complaint, maxLines: null, decoration: InputDecoration(labelText: clt('cl_complaint'))),
                  TextField(controller: _vitals, maxLines: null, decoration: InputDecoration(labelText: clt('cl_vitals'))),
                  TextField(controller: _diagnosis, maxLines: null, decoration: InputDecoration(labelText: clt('cl_diagnosis'))),
                  TextField(controller: _notes, maxLines: null, decoration: InputDecoration(labelText: clt('cl_notes'))),
                ]),
                _section(context, clt('cl_prescription'), <Widget>[
                  for (final row in _drugs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: _productField(
                                  controller: row.name,
                                  label: clt('cl_drug'),
                                  services: false,
                                  enabled: !row.locked,
                                  onPick: (p) => setState(() {
                                    row.name.text = p.name;
                                    row.productId = p.id;
                                  }),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              clinicBadge(
                                context,
                                row.productId == null ? clt('cl_external') : clt('cl_from_stock'),
                                row.productId == null ? AppColors.of(context).muted : AppColors.of(context).success,
                              ),
                              if (!row.locked)
                                IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () => setState(() {
                                    _drugs.remove(row);
                                    row.dispose();
                                  }),
                                ),
                            ],
                          ),
                          Row(
                            children: <Widget>[
                              Expanded(child: TextField(controller: row.dose, enabled: !row.locked, decoration: InputDecoration(labelText: clt('cl_dose')))),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(child: TextField(controller: row.frequency, enabled: !row.locked, decoration: InputDecoration(labelText: clt('cl_frequency')))),
                            ],
                          ),
                          Row(
                            children: <Widget>[
                              Expanded(child: TextField(controller: row.duration, enabled: !row.locked, decoration: InputDecoration(labelText: clt('cl_duration')))),
                              const SizedBox(width: AppSpacing.sm),
                              SizedBox(
                                width: 90,
                                child: TextField(
                                  controller: row.qty,
                                  enabled: !row.locked,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: InputDecoration(labelText: clt('cl_qty')),
                                ),
                              ),
                            ],
                          ),
                          const Divider(),
                        ],
                      ),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Wrap(
                      spacing: AppSpacing.sm,
                      children: <Widget>[
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            final p = await pickMedicine(context, _products);
                            if (p == null || !mounted) return;
                            setState(() {
                              final row = _DrugRow();
                              row.name.text = <String>[p.name, if ((p.strength ?? '').isNotEmpty && !p.name.contains(p.strength!)) p.strength!].join(' ');
                              row.productId = p.id;
                              _drugs.add(row);
                            });
                          },
                          icon: const Icon(Icons.medication_outlined),
                          label: Text(clt('cl_pick_from_pharmacy')),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _drugs.add(_DrugRow())),
                          icon: const Icon(Icons.add),
                          label: Text(clt('cl_add_drug')),
                        ),
                      ],
                    ),
                  ),
                ]),
                _section(context, clt('cl_tests'), <Widget>[
                  for (final row in _tests)
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _productField(
                            controller: row.name,
                            label: clt('cl_test'),
                            services: true,
                            onPick: (p) => setState(() {
                              row.name.text = p.name;
                              row.productId = p.id;
                              row.price.text = p.sellPrice == 0 ? '' : Formatters.number(p.sellPrice);
                            }),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        SizedBox(
                          width: 100,
                          child: TextField(
                            controller: row.price,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(labelText: clt('cl_price')),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            _tests.remove(row);
                            row.dispose();
                          }),
                        ),
                      ],
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _tests.add(_TestRow())),
                      icon: const Icon(Icons.add),
                      label: Text(clt('cl_add_test')),
                    ),
                  ),
                  if (_tests.isNotEmpty)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _resultsToDoctor,
                      title: Text(clt('cl_results_to_doctor')),
                      subtitle: Text(clt('cl_results_to_doctor_hint')),
                      onChanged: (v) => setState(() => _resultsToDoctor = v ?? true),
                    ),
                ]),
                _section(context, clt('cl_next_step'), <Widget>[
                  Text(clt('cl_next_step_hint'), style: theme.textTheme.bodySmall),
                  for (final d in ClinicDisposition.all)
                    RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      value: d,
                      groupValue: (hasNewTests && _disposition == ClinicDisposition.pharmacy) ? ClinicDisposition.lab : _disposition,
                      title: Text(clt('cl_disp_$d')),
                      subtitle: Text(clt('cl_disp_${d}_hint')),
                      onChanged: (v) => setState(() => _disposition = v ?? _disposition),
                    ),
                  if (_disposition == ClinicDisposition.externalLab)
                    TextField(controller: _externalLab, decoration: InputDecoration(labelText: clt('cl_external_lab_name'))),
                  if (_disposition == ClinicDisposition.referral) ...<Widget>[
                    TextField(controller: _referralTo, decoration: InputDecoration(labelText: clt('cl_referral_to'))),
                    TextField(controller: _referralNote, maxLines: null, decoration: InputDecoration(labelText: clt('cl_referral_note'))),
                  ],
                  if (_disposition == ClinicDisposition.admission)
                    Row(
                      children: <Widget>[
                        Expanded(child: TextField(controller: _bed, decoration: InputDecoration(labelText: clt('cl_bed')))),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: _bedRate,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(labelText: clt('cl_bed_rate')),
                          ),
                        ),
                      ],
                    ),
                  if ((_disposition == ClinicDisposition.lab || _disposition == ClinicDisposition.externalLab) && !hasNewTests)
                    Text(clt('cl_add_tests_first'), style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).warning)),
                ]),
                _section(context, clt('cl_history'), <Widget>[
                  if (_history.isEmpty) Text(clt('cl_no_history'), style: theme.textTheme.bodySmall),
                  for (final h in _history)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(clt('cl_visit_on', <String, Object>{'date': Formatters.date(h.visit.arrivedAt)})),
                      subtitle: Text(
                        <String>[
                          if ((h.record?.diagnosis ?? '').isNotEmpty) h.record!.diagnosis!,
                          ...h.prescription.map((p) => p.drugName),
                        ].join(' · '),
                      ),
                    ),
                ]),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.icon(
                  onPressed: _busy ? null : _finish,
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(clt('cl_finish_consult')),
                ),
              ],
            ),
    );
  }
}

// ---------------- المعمل ----------------

/// المعمل: الفحوصات المطلوبة (من غير التشخيص) وتسجيل النتائج.
class LabVisitScreen extends StatefulWidget {
  const LabVisitScreen({super.key, required this.visitId});

  final int visitId;

  @override
  State<LabVisitScreen> createState() => _LabVisitScreenState();
}

class _LabVisitScreenState extends State<LabVisitScreen> {
  late final ClinicRepository _repo = clinicRepoOf(context);
  ClinicVisit? _visit;
  List<LabOrder> _tests = const <LabOrder>[];
  final Map<int, TextEditingController> _results = <int, TextEditingController>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in _results.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final visit = await _repo.getVisit(widget.visitId);
    final tests = await _repo.labOrders(widget.visitId);
    if (!mounted) return;
    setState(() {
      _visit = visit;
      _tests = tests;
      for (final t in tests) {
        _results.putIfAbsent(t.id!, () => TextEditingController(text: t.result ?? ''));
      }
    });
  }

  Future<void> _saveAll() async {
    for (final t in _tests) {
      final ctl = _results[t.id!];
      if (ctl == null) continue;
      if ((ctl.text.trim()) == (t.result ?? '')) continue;
      await _repo.saveResult(t.id!, result: ctl.text);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visit = _visit;
    return AppPage(
      title: visit == null ? clt('cl_tab_lab') : '${clt('cl_ticket', <String, Object>{'n': visit.ticket})} · ${visit.patientName}',
      actions: <Widget>[
        IconButton(
          tooltip: clt('cl_print_request'),
          icon: const Icon(Icons.print_outlined),
          onPressed: visit == null ? null : () => printLabRequest(context, _repo, widget.visitId),
        ),
      ],
      body: visit == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                if (visit.resultsToDoctor)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: clinicBadge(context, clt('cl_print_results_back'), AppColors.of(context).info),
                  ),
                _section(context, clt('cl_tests'), <Widget>[
                  for (final t in _tests)
                    TextField(
                      controller: _results[t.id!],
                      maxLines: null,
                      decoration: InputDecoration(labelText: t.testName, hintText: clt('cl_result')),
                    ),
                ]),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                            await _saveAll();
                            if (mounted) showAppSnackBar(context, clt('cl_save_results'), type: AppSnackType.success);
                            await _load();
                          }),
                  child: Text(clt('cl_save_results')),
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                            await _saveAll();
                            await _repo.completeLab(widget.visitId);
                            if (!mounted) return;
                            showAppSnackBar(
                              context,
                              visit.resultsToDoctor ? clt('cl_lab_back_doctor') : clt('cl_lab_to_pharmacy'),
                              type: AppSnackType.success,
                            );
                            Navigator.of(context).pop();
                          }),
                  icon: const Icon(Icons.check),
                  label: Text(clt('cl_complete_lab')),
                ),
              ],
            ),
    );
  }
}

// ---------------- الصيدلية والحساب ----------------

/// الصيدلية: صرف الروشتة من المخزون وتحصيل الكشف والفحوصات والأدوية بفاتورة واحدة.
class PharmacyVisitScreen extends StatefulWidget {
  const PharmacyVisitScreen({super.key, required this.visitId});

  final int visitId;

  @override
  State<PharmacyVisitScreen> createState() => _PharmacyVisitScreenState();
}

class _PharmacyVisitScreenState extends State<PharmacyVisitScreen> {
  late final ClinicRepository _repo = clinicRepoOf(context);
  ClinicVisit? _visit;
  List<ClinicBillLine> _lines = const <ClinicBillLine>[];
  List<PrescriptionItem> _items = const <PrescriptionItem>[];
  final Map<int, TextEditingController> _qty = <int, TextEditingController>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final visit = await _repo.getVisit(widget.visitId);
    final lines = await _repo.billPreview(widget.visitId);
    final items = await _repo.prescription(widget.visitId);
    if (!mounted) return;
    setState(() {
      _visit = visit;
      _lines = lines;
      _items = items;
      for (final l in lines) {
        if (l.itemId != null) _qty.putIfAbsent(l.itemId!, () => TextEditingController(text: Formatters.number(l.quantity)));
      }
    });
  }

  double get _total {
    var t = 0.0;
    for (final l in _lines) {
      final q = l.itemId == null ? l.quantity : (_num(_qty[l.itemId!]?.text ?? '') ?? l.quantity);
      t += q * l.unitPrice;
    }
    return t;
  }

  Future<void> _checkout() async {
    final visit = _visit;
    if (visit == null || _busy) return;
    String method = 'cash';
    if (_total > 0) {
      final chosen = await showPaymentMethodDialog(context, hasCustomer: visit.subscriberId != null);
      if (chosen == null) return;
      method = chosen;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await _repo.checkout(
        widget.visitId,
        dispense: <DispenseLine>[
          for (final l in _lines)
            if (l.itemId != null) DispenseLine(itemId: l.itemId!, productId: l.productId, quantity: _num(_qty[l.itemId!]?.text ?? '') ?? l.quantity),
        ],
        consultLabel: clt('cl_consult_line'),
        bedLabel: clt('cl_bed_line'),
        paymentMethod: method,
      );
      if (!mounted) return;
      showAppSnackBar(context, clt('cl_checked_out'), type: AppSnackType.success);
      Navigator.of(context).pop();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visit = _visit;
    final external = _items.where((i) => i.productId == null).toList();
    return AppPage(
      title: visit == null ? clt('cl_tab_pharmacy') : '${clt('cl_ticket', <String, Object>{'n': visit.ticket})} · ${visit.patientName}',
      actions: <Widget>[
        IconButton(
          tooltip: clt('cl_print_prescription'),
          icon: const Icon(Icons.print_outlined),
          onPressed: visit == null ? null : () => printPrescription(context, _repo, widget.visitId),
        ),
      ],
      body: visit == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                _section(context, clt('cl_prescription'), <Widget>[
                  for (final i in _items)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(i.drugName),
                      subtitle: i.directions.isEmpty ? null : Text(i.directions),
                    ),
                  if (external.isNotEmpty) ...<Widget>[
                    const Divider(),
                    Text(clt('cl_external_drugs'), style: Theme.of(context).textTheme.bodySmall),
                    for (final i in external) Text('• ${i.drugName}'),
                  ],
                ]),
                _section(context, clt('cl_bill'), <Widget>[
                  if (_lines.isEmpty) Text(clt('cl_nothing_to_bill')),
                  for (final l in _lines)
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(switch (l.kind) {
                            'consult' => clt('cl_consult_line'),
                            'bed' => clt('cl_bed_bill_line', <String, Object>{'bed': l.name, 'n': Formatters.number(l.quantity)}),
                            _ => l.name,
                          }),
                        ),
                        if (l.itemId != null)
                          SizedBox(
                            width: 80,
                            child: TextField(
                              controller: _qty[l.itemId!],
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(labelText: clt('cl_qty')),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(Formatters.money(l.unitPrice)),
                      ],
                    ),
                  const Divider(),
                  Text(clt('cl_total', <String, Object>{'amount': Formatters.money(_total)}), style: Theme.of(context).textTheme.titleMedium),
                ]),
                FilledButton.icon(
                  onPressed: _busy ? null : _checkout,
                  icon: const Icon(Icons.point_of_sale_outlined),
                  label: Text(_lines.isEmpty ? clt('cl_dispense_none') : clt('cl_dispense')),
                ),
              ],
            ),
    );
  }
}
