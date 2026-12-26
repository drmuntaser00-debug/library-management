import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/data_exception.dart';
import '../../data/repositories/clinic_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../l10n/clinic_strings.dart';
import '../../models/clinic.dart';
import '../../models/product.dart';
import '../../models/sale.dart';
import '../../services/platform/desktop_platform.dart';
import '../../services/security/permissions.dart';
import '../../state/app_events.dart';
import '../../state/auth_state.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/barcode_scanner_sheet.dart';
import '../../widgets/surface_card.dart';
import 'clinic_screen.dart';

double? _num(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

/// تصنيف الفحوصات في كتالوج الخدمات.
const String kLabTestCategory = 'lab_test';

/// أشكال الدواء الشائعة (للفلترة والاختيار).
const List<String> kDosageForms = <String>['tablet', 'capsule', 'syrup', 'injection', 'drops', 'cream', 'inhaler', 'suppository', 'sachet', 'other'];

/// اسم شكل الدواء. لو الشكل مكتوب بإيد (من استيراد أو مزامنة) بيظهر زي ما هو.
String dosageFormLabel(String? form) {
  if (form == null || form.trim().isEmpty) return '';
  final key = 'cl_form_${form.trim()}';
  final label = clt(key);
  return label == key ? form.trim() : label;
}

/// شاشة بتحدّث نفسها لما البيانات تتغير (من الجهاز ده أو من السيرفر).
mixin _Live<T extends StatefulWidget> on State<T> {
  Future<void> reload();

  @override
  void initState() {
    super.initState();
    AppEvents.instance.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reload();
    });
  }

  @override
  void dispose() {
    AppEvents.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) reload();
  }

  Future<void> guard(Future<void> Function() action) async {
    try {
      await action();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    }
  }
}

Widget _hint(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: SurfaceCard(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(Icons.info_outline, size: 20),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
          ],
        ),
      ),
    );

// ---------------- الأطباء ----------------

/// الأطباء: التخصص والعيادة والشيفت وأيام الشغل وسعر الكشف والإعادة، وحضور اليوم.
class ClinicDoctorsScreen extends StatefulWidget {
  const ClinicDoctorsScreen({super.key});

  @override
  State<ClinicDoctorsScreen> createState() => _ClinicDoctorsScreenState();
}

class _ClinicDoctorsScreenState extends State<ClinicDoctorsScreen> with _Live<ClinicDoctorsScreen> {
  List<DoctorProfile> _doctors = const <DoctorProfile>[];
  bool _loaded = false;

  @override
  Future<void> reload() async {
    final list = await clinicRepoOf(context).doctorProfiles(activeOnly: false);
    if (mounted) {
      setState(() {
        _doctors = list;
        _loaded = true;
      });
    }
  }

  Future<void> _edit(DoctorProfile p) async {
    final edited = await showDialog<DoctorProfile>(context: context, builder: (_) => _DoctorDialog(profile: p));
    if (edited == null || !mounted) return;
    await guard(() async {
      await clinicRepoOf(context).saveDoctorProfile(edited);
      if (mounted) showAppSnackBar(context, clt('cl_doctor_saved'), type: AppSnackType.success);
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    final canEdit = can(user, AppPermission.manageUsers) || can(user, AppPermission.manageSettings);
    final now = DateTime.now();
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return AppPage(
      title: clt('cl_doctors_title'),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                _hint(context, clt('cl_doctors_hint')),
                if (_doctors.isEmpty)
                  Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(clt('cl_no_doctors')))),
                for (final d in _doctors)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(child: Text(d.name, style: theme.textTheme.titleMedium)),
                              if (!d.isActive)
                                clinicBadge(context, clt('cl_doctor_inactive'), colors.muted)
                              else if (d.presentOn(now))
                                clinicBadge(context, clt('cl_doctor_present'), colors.success)
                              else if (!d.worksOn(now))
                                clinicBadge(context, clt('cl_doctor_day_off'), colors.muted)
                              else
                                clinicBadge(context, clt('cl_doctor_absent'), colors.warning),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            <String>[
                              if ((d.specialty ?? '').isNotEmpty) d.specialty!,
                              if ((d.room ?? '').isNotEmpty) clt('cl_room_n', <String, Object>{'room': d.room!}),
                              if ((d.shiftStart ?? '').isNotEmpty)
                                clt('cl_shift_range', <String, Object>{'from': d.shiftStart!, 'to': d.shiftEnd ?? '--'}),
                              if (d.workDays.isNotEmpty) (d.workDays.toList()..sort()).map((w) => clt('cl_day_$w')).join('، '),
                              if (d.consultFee > 0) '${clt('cl_consult_fee')}: ${Formatters.money(d.consultFee)}',
                              if (d.followupFee > 0) '${clt('cl_followup_fee')}: ${Formatters.money(d.followupFee)}',
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                          if (d.id == null)
                            Padding(
                              padding: const EdgeInsets.only(top: AppSpacing.xs),
                              child: Text(clt('cl_doctor_incomplete'), style: theme.textTheme.bodySmall?.copyWith(color: colors.warning)),
                            ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.sm,
                            children: <Widget>[
                              if (d.isActive && (canEdit || user?.id == d.userId))
                                d.presentOn(now)
                                    ? OutlinedButton.icon(
                                        onPressed: () => guard(() => clinicRepoOf(context).doctorCheck(d.userId, checkIn: false)),
                                        icon: const Icon(Icons.logout),
                                        label: Text(clt('cl_doctor_check_out')),
                                      )
                                    : FilledButton.tonalIcon(
                                        onPressed: () => guard(() => clinicRepoOf(context).doctorCheck(d.userId, checkIn: true)),
                                        icon: const Icon(Icons.login),
                                        label: Text(clt('cl_doctor_check_in')),
                                      ),
                              if (canEdit)
                                TextButton.icon(onPressed: () => _edit(d), icon: const Icon(Icons.edit_outlined), label: Text(clt('cl_edit'))),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _DoctorDialog extends StatefulWidget {
  const _DoctorDialog({required this.profile});

  final DoctorProfile profile;

  @override
  State<_DoctorDialog> createState() => _DoctorDialogState();
}

class _DoctorDialogState extends State<_DoctorDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.profile.name);
  late final TextEditingController _specialty = TextEditingController(text: widget.profile.specialty ?? '');
  late final TextEditingController _room = TextEditingController(text: widget.profile.room ?? '');
  late final TextEditingController _from = TextEditingController(text: widget.profile.shiftStart ?? '');
  late final TextEditingController _to = TextEditingController(text: widget.profile.shiftEnd ?? '');
  late final TextEditingController _fee = TextEditingController(text: widget.profile.consultFee == 0 ? '' : Formatters.number(widget.profile.consultFee));
  late final TextEditingController _followup =
      TextEditingController(text: widget.profile.followupFee == 0 ? '' : Formatters.number(widget.profile.followupFee));
  late final Set<int> _days = <int>{...widget.profile.workDays};
  late bool _active = widget.profile.isActive;

  @override
  void dispose() {
    for (final c in <TextEditingController>[_name, _specialty, _room, _from, _to, _fee, _followup]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime(TextEditingController ctl) async {
    final parts = ctl.text.split(':');
    final initial = TimeOfDay(hour: int.tryParse(parts.first) ?? 9, minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
    final t = await showTimePicker(context: context, initialTime: initial);
    if (t != null) ctl.text = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(clt('cl_doctor_edit')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(controller: _name, decoration: InputDecoration(labelText: clt('cl_doctor_name'))),
              TextField(controller: _specialty, decoration: InputDecoration(labelText: clt('cl_specialty'), hintText: clt('cl_specialty_hint'))),
              TextField(controller: _room, decoration: InputDecoration(labelText: clt('cl_room'))),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _from,
                      readOnly: true,
                      onTap: () => _pickTime(_from),
                      decoration: InputDecoration(labelText: clt('cl_shift_start')),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: _to,
                      readOnly: true,
                      onTap: () => _pickTime(_to),
                      decoration: InputDecoration(labelText: clt('cl_shift_end')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(clt('cl_work_days'), style: Theme.of(context).textTheme.labelLarge),
              Wrap(
                spacing: AppSpacing.xs,
                children: <Widget>[
                  for (final d in const <int>[6, 7, 1, 2, 3, 4, 5])
                    FilterChip(
                      label: Text(clt('cl_day_$d')),
                      selected: _days.contains(d),
                      onSelected: (on) => setState(() => on ? _days.add(d) : _days.remove(d)),
                    ),
                ],
              ),
              Text(clt('cl_work_days_hint'), style: Theme.of(context).textTheme.bodySmall),
              TextField(
                controller: _fee,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: clt('cl_consult_fee')),
              ),
              TextField(
                controller: _followup,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: clt('cl_followup_fee')),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                title: Text(clt('cl_doctor_active')),
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(DoctorProfile(
            id: widget.profile.id,
            userId: widget.profile.userId,
            name: _name.text.trim().isEmpty ? widget.profile.name : _name.text.trim(),
            specialty: _specialty.text,
            room: _room.text,
            shiftStart: _from.text,
            shiftEnd: _to.text,
            workDays: _days,
            consultFee: _num(_fee.text) ?? 0,
            followupFee: _num(_followup.text) ?? 0,
            checkedInAt: widget.profile.checkedInAt,
            checkedOutAt: widget.profile.checkedOutAt,
            isActive: _active,
          )),
          child: Text(MaterialLocalizations.of(context).saveButtonLabel),
        ),
      ],
    );
  }
}

// ---------------- سجل المرضى ----------------

/// سجل المرضى: كل مريض برقم ملف ثابت. التسجيل بيبدأ بالتليفون عشان المريض
/// ما يتسجلش مرتين.
class ClinicPatientsScreen extends StatefulWidget {
  const ClinicPatientsScreen({super.key});

  @override
  State<ClinicPatientsScreen> createState() => _ClinicPatientsScreenState();
}

class _ClinicPatientsScreenState extends State<ClinicPatientsScreen> with _Live<ClinicPatientsScreen> {
  final TextEditingController _search = TextEditingController();
  List<PatientRecord> _patients = const <PatientRecord>[];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final list = await clinicRepoOf(context).patients(search: _search.text);
    if (mounted) setState(() => _patients = list);
  }

  Future<void> _add() async {
    final patient = await showRegisterPatientDialog(context);
    if (patient != null && mounted) {
      showAppSnackBar(context, clt('cl_patient_saved', <String, Object>{'no': patient.fileNo}), type: AppSnackType.success);
    }
  }

  Future<void> _open(PatientRecord p) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(title: Text(p.name), subtitle: Text('${clt('cl_file_no')}: ${p.fileNo}')),
            ListTile(
              leading: const Icon(Icons.how_to_reg_outlined),
              title: Text(clt('cl_check_in_now')),
              subtitle: Text(clt('cl_check_in_now_hint')),
              onTap: () => Navigator.of(context).pop('in'),
            ),
            ListTile(
              leading: const Icon(Icons.event_outlined),
              title: Text(clt('cl_book_doctor')),
              subtitle: Text(clt('cl_book_doctor_hint')),
              onTap: () => Navigator.of(context).pop('book'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'in') await clinicCheckInFlow(context, patient: p);
    if (choice == 'book') await clinicBookFlow(context, patient: p);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    return AppPage(
      title: clt('cl_patients_title'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(clt('cl_new_patient')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          _hint(context, clt('cl_patients_hint')),
          TextField(
            controller: _search,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: clt('cl_patient_search')),
            onChanged: (_) => reload(),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_patients.isEmpty)
            Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(clt('cl_no_patients')))),
          for (final p in _patients)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: SurfaceCard(
                onTap: () => _open(p),
                child: Row(
                  children: <Widget>[
                    CircleAvatar(child: Text(p.fileNo.length > 3 ? p.fileNo.substring(p.fileNo.length - 3) : p.fileNo)),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(p.name, style: theme.textTheme.titleSmall),
                          Text(
                            <String>[
                              '${clt('cl_file_no')} ${p.fileNo}',
                              if ((p.phone ?? '').isNotEmpty) p.phone!,
                              if (p.ageOn(now) != null) clt('cl_age_years', <String, Object>{'n': p.ageOn(now)!}),
                              if ((p.gender ?? '').isNotEmpty) clt('cl_gender_${p.gender}'),
                              clt('cl_source_${p.source}'),
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_left),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 72),
        ],
      ),
    );
  }
}

/// تسجيل مريض جديد: التليفون الأول، ولو مسجّل قبل كده بيرجع ملفه.
Future<PatientRecord?> showRegisterPatientDialog(BuildContext context, {String? name, String? phone, String source = PatientSource.walkIn}) {
  return showDialog<PatientRecord>(
    context: context,
    builder: (_) => _RegisterPatientDialog(repo: clinicRepoOf(context), name: name, phone: phone, source: source, branchId: context.read<BranchState>().currentBranchId),
  );
}

class _RegisterPatientDialog extends StatefulWidget {
  const _RegisterPatientDialog({required this.repo, this.name, this.phone, required this.source, this.branchId});

  final ClinicRepository repo;
  final String? name;
  final String? phone;
  final String source;
  final int? branchId;

  @override
  State<_RegisterPatientDialog> createState() => _RegisterPatientDialogState();
}

class _RegisterPatientDialogState extends State<_RegisterPatientDialog> {
  late final TextEditingController _phone = TextEditingController(text: widget.phone ?? '');
  late final TextEditingController _name = TextEditingController(text: widget.name ?? '');
  final TextEditingController _address = TextEditingController();
  late String _source = widget.source;
  String? _gender;
  DateTime? _birth;
  PatientRecord? _existing;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final found = await widget.repo.patientByPhone(_phone.text);
    if (mounted) setState(() => _existing = found);
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_existing != null) {
      Navigator.of(context).pop(_existing);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await widget.repo.registerPatient(
        name: _name.text,
        phone: _phone.text,
        gender: _gender,
        birthDate: _birth,
        source: _source,
        address: _address.text,
        branchId: widget.branchId,
      );
      if (mounted) Navigator.of(context).pop(p);
    } on DataException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(clt('cl_new_patient')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: clt('cl_phone'), helperText: clt('cl_phone_first_hint')),
                onChanged: (_) => _lookup(),
              ),
              if (_existing != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Text(
                    clt('cl_patient_exists', <String, Object>{'name': _existing!.name, 'no': _existing!.fileNo}),
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.of(context).info),
                  ),
                )
              else ...<Widget>[
                TextField(controller: _name, decoration: InputDecoration(labelText: clt('cl_patient_name'))),
                const SizedBox(height: AppSpacing.sm),
                SegmentedButton<String>(
                  segments: <ButtonSegment<String>>[
                    for (final s in PatientSource.all) ButtonSegment<String>(value: s, label: Text(clt('cl_source_$s'))),
                  ],
                  selected: <String>{_source},
                  onSelectionChanged: (v) => setState(() => _source = v.first),
                ),
                DropdownButtonFormField<String>(
                  value: _gender,
                  decoration: InputDecoration(labelText: clt('cl_gender')),
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(value: 'male', child: Text(clt('cl_gender_male'))),
                    DropdownMenuItem<String>(value: 'female', child: Text(clt('cl_gender_female'))),
                  ],
                  onChanged: (v) => setState(() => _gender = v),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(clt('cl_birth_date')),
                  subtitle: Text(_birth == null ? clt('cl_optional') : Formatters.date(_birth)),
                  trailing: const Icon(Icons.cake_outlined),
                  onTap: () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _birth ?? DateTime(now.year - 30),
                      firstDate: DateTime(1900),
                      lastDate: now,
                    );
                    if (d != null) setState(() => _birth = d);
                  },
                ),
                TextField(controller: _address, decoration: InputDecoration(labelText: clt('cl_address'))),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(_error!, style: TextStyle(color: AppColors.of(context).danger)),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_existing != null ? clt('cl_use_file') : clt('cl_register'))),
      ],
    );
  }
}

// ---------------- كتالوج الأدوية ----------------

/// أدوية الصيدلية: الاسم التجاري والعلمي والشكل والتركيز والباركود والسعر
/// والمخزون. الطبيب بيختار منها في الروشتة بالبحث والفلترة.
class ClinicMedicinesScreen extends StatefulWidget {
  const ClinicMedicinesScreen({super.key});

  @override
  State<ClinicMedicinesScreen> createState() => _ClinicMedicinesScreenState();
}

class _ClinicMedicinesScreenState extends State<ClinicMedicinesScreen> with _Live<ClinicMedicinesScreen> {
  final TextEditingController _search = TextEditingController();
  List<Product> _items = const <Product>[];
  String? _form;
  bool _lowOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final all = await context.read<ProductRepository>().list(search: _search.text, branchId: context.read<BranchState>().currentBranchId);
    if (!mounted) return;
    setState(() {
      _items = all.where((p) => !p.isService && (_form == null || p.dosageForm == _form) && (!_lowOnly || p.isLowStock || p.isOutOfStock)).toList();
    });
  }

  Future<void> _edit([Product? p]) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => MedicineDialog(product: p));
    if (saved == true && mounted) showAppSnackBar(context, clt('cl_medicine_saved'), type: AppSnackType.success);
  }

  Future<void> _scan() async {
    if (!supportsCameraScanner) return;
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const FractionallySizedBox(heightFactor: 0.8, child: BarcodeScannerSheet()),
    );
    if (code == null || !mounted) return;
    final found = await context.read<ProductRepository>().list(search: code, branchId: context.read<BranchState>().currentBranchId);
    if (!mounted) return;
    final match = found.where((p) => p.barcode == code).toList();
    if (match.isNotEmpty) {
      await _edit(match.first);
    } else {
      final saved = await showDialog<bool>(context: context, builder: (_) => MedicineDialog(barcode: code));
      if (saved == true && mounted) showAppSnackBar(context, clt('cl_medicine_saved'), type: AppSnackType.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final user = context.watch<AuthState>().currentUser;
    final canEdit = can(user, AppPermission.manageProducts) || can(user, AppPermission.manageInventory);
    return AppPage(
      title: clt('cl_medicines_title'),
      actions: <Widget>[
        if (canEdit && supportsCameraScanner) IconButton(tooltip: clt('cl_scan_barcode'), onPressed: _scan, icon: const Icon(Icons.qr_code_scanner)),
      ],
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text(clt('cl_add_medicine')))
          : null,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          _hint(context, clt('cl_medicines_hint')),
          TextField(
            controller: _search,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: clt('cl_medicine_search')),
            onChanged: (_) => reload(),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              ChoiceChip(label: Text(clt('cl_all_forms')), selected: _form == null, onSelected: (_) => setState(() => _form = null)),
              for (final f in kDosageForms)
                ChoiceChip(label: Text(dosageFormLabel(f)), selected: _form == f, onSelected: (_) {
                  setState(() => _form = f);
                  reload();
                }),
              FilterChip(label: Text(clt('cl_low_stock_only')), selected: _lowOnly, onSelected: (v) {
                setState(() => _lowOnly = v);
                reload();
              }),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (_items.isEmpty)
            Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(clt('cl_no_medicines')))),
          for (final p in _items)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: SurfaceCard(
                onTap: canEdit ? () => _edit(p) : null,
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.medication_outlined),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Wrap(
                            spacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Text(<String>[p.name, if ((p.strength ?? '').isNotEmpty && !p.name.contains(p.strength!)) p.strength!].join(' '), style: theme.textTheme.titleSmall),
                              if (p.requiresPrescription)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(color: colors.warning.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
                                  child: Text(clt('cl_rx_badge'), style: TextStyle(color: colors.warning, fontSize: 11, fontWeight: FontWeight.w700)),
                                ),
                            ],
                          ),
                          Text(
                            <String>[
                              if ((p.genericName ?? '').isNotEmpty) p.genericName!,
                              if ((p.dosageForm ?? '').isNotEmpty) dosageFormLabel(p.dosageForm),
                              if ((p.barcode ?? '').isNotEmpty) p.barcode!,
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(Formatters.money(p.sellPrice), style: theme.textTheme.titleSmall),
                        Text(
                          clt('cl_in_stock', <String, Object>{'n': Formatters.number(p.stock)}),
                          style: theme.textTheme.bodySmall?.copyWith(color: p.isOutOfStock ? colors.danger : (p.isLowStock ? colors.warning : null)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 72),
        ],
      ),
    );
  }
}

/// إضافة أو تعديل دواء.
class MedicineDialog extends StatefulWidget {
  const MedicineDialog({super.key, this.product, this.barcode});

  final Product? product;
  final String? barcode;

  @override
  State<MedicineDialog> createState() => _MedicineDialogState();
}

class _MedicineDialogState extends State<MedicineDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.product?.name ?? '');
  late final TextEditingController _generic = TextEditingController(text: widget.product?.genericName ?? '');
  late final TextEditingController _strength = TextEditingController(text: widget.product?.strength ?? '');
  late final TextEditingController _barcode = TextEditingController(text: widget.product?.barcode ?? widget.barcode ?? '');
  late final TextEditingController _price = TextEditingController(text: _fmt(widget.product?.sellPrice));
  late final TextEditingController _cost = TextEditingController(text: _fmt(widget.product?.buyPrice));
  late final TextEditingController _stock = TextEditingController(text: widget.product == null ? '' : Formatters.number(widget.product!.stock));
  late final TextEditingController _min = TextEditingController(text: _fmt(widget.product?.minStock));

  static String _fmt(double? v) => (v == null || v == 0) ? '' : Formatters.number(v);
  late String? _form = widget.product?.dosageForm;
  late bool _rx = widget.product?.requiresPrescription ?? false;
  late bool _online = widget.product?.onlineVisible ?? false;
  String? _error;

  @override
  void dispose() {
    for (final c in <TextEditingController>[_name, _generic, _strength, _barcode, _price, _cost, _stock, _min]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _scan() async {
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const FractionallySizedBox(heightFactor: 0.8, child: BarcodeScannerSheet()),
    );
    if (code != null) _barcode.text = code;
  }

  Future<void> _save() async {
    final repo = context.read<ProductRepository>();
    final p = widget.product;
    try {
      if (p == null) {
        final created = await repo.create(
          name: _name.text,
          barcode: _barcode.text.trim().isEmpty ? null : _barcode.text,
          category: clt('cl_medicines_category'),
          buyPrice: _num(_cost.text) ?? 0,
          sellPrice: _num(_price.text) ?? 0,
          stock: _num(_stock.text) ?? 0,
          minStock: _num(_min.text) ?? 0,
          unit: clt('cl_unit_pack'),
          branchId: context.read<BranchState>().currentBranchId,
          genericName: _generic.text,
          dosageForm: _form,
          strength: _strength.text,
        );
        await repo.setRequiresPrescription(created.id!, _rx);
        await repo.setOnlineVisible(created.id!, _online && !_rx);
      } else {
        String? clean(String v) => v.trim().isEmpty ? null : v.trim();
        await repo.update(Product(
          id: p.id,
          name: _name.text.trim().isEmpty ? p.name : _name.text.trim(),
          barcode: clean(_barcode.text),
          category: p.category,
          buyPrice: _num(_cost.text) ?? p.buyPrice,
          sellPrice: _num(_price.text) ?? p.sellPrice,
          stock: p.stock,
          minStock: _num(_min.text) ?? p.minStock,
          unit: p.unit,
          description: p.description,
          imageUrl: p.imageUrl,
          branchId: p.branchId,
          taxExempt: p.taxExempt,
          shelfCode: p.shelfCode,
          genericName: clean(_generic.text),
          dosageForm: _form,
          strength: clean(_strength.text),
          kitchenStation: p.kitchenStation,
          serviceKind: p.serviceKind,
          onlineVisible: _online && !_rx,
          requiresPrescription: _rx,
          createdAt: p.createdAt,
          updatedAt: DateTime.now(),
        ));
      }
      if (mounted) Navigator.of(context).pop(true);
    } on DataException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.product == null ? clt('cl_add_medicine') : clt('cl_edit_medicine')),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: _barcode,
                decoration: InputDecoration(
                  labelText: clt('cl_barcode'),
                  helperText: clt('cl_barcode_hint'),
                  suffixIcon: supportsCameraScanner ? IconButton(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner)) : null,
                ),
              ),
              TextField(controller: _name, decoration: InputDecoration(labelText: clt('cl_brand_name'))),
              TextField(controller: _generic, decoration: InputDecoration(labelText: clt('cl_generic_name'), helperText: clt('cl_generic_hint'))),
              Row(
                children: <Widget>[
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _form,
                      decoration: InputDecoration(labelText: clt('cl_dosage_form')),
                      items: <DropdownMenuItem<String>>[
                        for (final f in kDosageForms) DropdownMenuItem<String>(value: f, child: Text(dosageFormLabel(f))),
                      ],
                      onChanged: (v) => setState(() => _form = v),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: TextField(controller: _strength, decoration: InputDecoration(labelText: clt('cl_strength'), hintText: '500 mg'))),
                ],
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _price,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: clt('cl_sell_price')),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: _cost,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: clt('cl_buy_price')),
                    ),
                  ),
                ],
              ),
              Row(
                children: <Widget>[
                  if (widget.product == null)
                    Expanded(
                      child: TextField(
                        controller: _stock,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: clt('cl_opening_stock')),
                      ),
                    ),
                  if (widget.product == null) const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: _min,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: clt('cl_min_stock'), helperText: clt('cl_min_stock_hint')),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _rx,
                title: Text(clt('cl_requires_rx')),
                subtitle: Text(clt('cl_requires_rx_hint')),
                onChanged: (v) => setState(() => _rx = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _online && !_rx,
                title: Text(clt('cl_show_online')),
                subtitle: Text(_rx ? clt('cl_show_online_rx') : clt('cl_show_online_hint')),
                onChanged: _rx ? null : (v) => setState(() => _online = v),
              ),
              if (widget.product != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(clt('cl_stock_from_inventory'), style: Theme.of(context).textTheme.bodySmall),
                ),
              if (_error != null) Text(_error!, style: TextStyle(color: AppColors.of(context).danger)),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(onPressed: _save, child: Text(MaterialLocalizations.of(context).saveButtonLabel)),
      ],
    );
  }
}

/// اختيار دواء للروشتة: بحث بالاسم التجاري أو العلمي وفلترة بالشكل، والمتوفر الأول.
Future<Product?> pickMedicine(BuildContext context, List<Product> products) {
  return showModalBottomSheet<Product>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _MedicinePicker(products: products.where((p) => !p.isService).toList())),
  );
}

class _MedicinePicker extends StatefulWidget {
  const _MedicinePicker({required this.products});

  final List<Product> products;

  @override
  State<_MedicinePicker> createState() => _MedicinePickerState();
}

class _MedicinePickerState extends State<_MedicinePicker> {
  String _term = '';
  String? _form;
  bool _inStock = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final t = _term.trim().toLowerCase();
    final list = widget.products.where((p) {
      if (_form != null && p.dosageForm != _form) return false;
      if (_inStock && p.isOutOfStock) return false;
      if (t.isEmpty) return true;
      return p.name.toLowerCase().contains(t) || (p.genericName ?? '').toLowerCase().contains(t) || (p.barcode ?? '').contains(t);
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return Padding(
      padding: EdgeInsets.only(left: AppSpacing.lg, right: AppSpacing.lg, top: AppSpacing.lg, bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(clt('cl_pick_medicine'), style: theme.textTheme.titleMedium),
          TextField(
            autofocus: true,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: clt('cl_medicine_search')),
            onChanged: (v) => setState(() => _term = v),
          ),
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                FilterChip(label: Text(clt('cl_in_stock_only')), selected: _inStock, onSelected: (v) => setState(() => _inStock = v)),
                const SizedBox(width: AppSpacing.xs),
                ChoiceChip(label: Text(clt('cl_all_forms')), selected: _form == null, onSelected: (_) => setState(() => _form = null)),
                for (final f in kDosageForms) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  ChoiceChip(label: Text(dosageFormLabel(f)), selected: _form == f, onSelected: (_) => setState(() => _form = f)),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text(clt('cl_no_medicines')))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final p = list[i];
                      return ListTile(
                        leading: const Icon(Icons.medication_outlined),
                        title: Text(<String>[p.name, if ((p.strength ?? '').isNotEmpty && !p.name.contains(p.strength!)) p.strength!].join(' ')),
                        subtitle: Text(<String>[
                          if ((p.genericName ?? '').isNotEmpty) p.genericName!,
                          if ((p.dosageForm ?? '').isNotEmpty) dosageFormLabel(p.dosageForm),
                        ].join(' · ')),
                        trailing: Text(
                          clt('cl_in_stock', <String, Object>{'n': Formatters.number(p.stock)}),
                          style: theme.textTheme.bodySmall?.copyWith(color: p.isOutOfStock ? colors.danger : (p.isLowStock ? colors.warning : colors.success)),
                        ),
                        onTap: () => Navigator.of(context).pop(p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------- كتالوج الفحوصات ----------------

/// فحوصات معمل العيادة وأسعارها (بتظهر للطبيب لما يطلب فحص).
class ClinicTestsScreen extends StatefulWidget {
  const ClinicTestsScreen({super.key});

  @override
  State<ClinicTestsScreen> createState() => _ClinicTestsScreenState();
}

class _ClinicTestsScreenState extends State<ClinicTestsScreen> with _Live<ClinicTestsScreen> {
  List<Product> _tests = const <Product>[];

  @override
  Future<void> reload() async {
    final all = await context.read<ProductRepository>().list(branchId: context.read<BranchState>().currentBranchId);
    if (mounted) setState(() => _tests = all.where((p) => p.isService).toList());
  }

  Future<void> _edit([Product? p]) async {
    final name = TextEditingController(text: p?.name ?? '');
    final price = TextEditingController(text: p == null || p.sellPrice == 0 ? '' : Formatters.number(p.sellPrice));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(p == null ? clt('cl_add_test') : clt('cl_edit_test')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(controller: name, decoration: InputDecoration(labelText: clt('cl_test'))),
            TextField(
              controller: price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: clt('cl_price')),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(MaterialLocalizations.of(context).saveButtonLabel)),
        ],
      ),
    );
    if (ok == true && mounted) {
      await guard(() async {
        final repo = context.read<ProductRepository>();
        if (p == null) {
          await repo.create(
            name: name.text,
            category: kLabTestCategory,
            sellPrice: _num(price.text) ?? 0,
            unit: SaleItemDraft.serviceUnit,
            branchId: context.read<BranchState>().currentBranchId,
          );
        } else {
          await repo.update(p.copyWith(name: name.text.trim().isEmpty ? p.name : name.text.trim(), sellPrice: _num(price.text) ?? p.sellPrice));
        }
        AppEvents.instance.notifyDataChanged('products');
      });
    }
    name.dispose();
    price.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    final canEdit = can(user, AppPermission.manageProducts);
    return AppPage(
      title: clt('cl_tests_title'),
      floatingActionButton:
          canEdit ? FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text(clt('cl_add_test'))) : null,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          _hint(context, clt('cl_tests_hint')),
          if (_tests.isEmpty) Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(clt('cl_no_tests')))),
          for (final t in _tests)
            ListTile(
              leading: const Icon(Icons.biotech_outlined),
              title: Text(t.name),
              trailing: Text(Formatters.money(t.sellPrice)),
              onTap: canEdit ? () => _edit(t) : null,
            ),
          const SizedBox(height: 72),
        ],
      ),
    );
  }
}

// ---------------- التنويم ----------------

/// المرضى المنوَّمين: السرير وسعر الليلة وعدد الليالي، والخروج بيوديهم للحساب.
class ClinicAdmissionsScreen extends StatefulWidget {
  const ClinicAdmissionsScreen({super.key});

  @override
  State<ClinicAdmissionsScreen> createState() => _ClinicAdmissionsScreenState();
}

class _ClinicAdmissionsScreenState extends State<ClinicAdmissionsScreen> with _Live<ClinicAdmissionsScreen> {
  List<ClinicVisit> _list = const <ClinicVisit>[];

  @override
  Future<void> reload() async {
    final list = await clinicRepoOf(context).atStation(ClinicStation.admitted, branchId: context.read<BranchState>().currentBranchId);
    if (mounted) setState(() => _list = list);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    return AppPage(
      title: clt('cl_admissions_title'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          _hint(context, clt('cl_admissions_hint')),
          if (_list.isEmpty) Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(clt('cl_no_admitted')))),
          for (final v in _list)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('${v.patientName} · ${clt('cl_ticket', <String, Object>{'n': v.ticket})}', style: theme.textTheme.titleSmall),
                    Text(
                      <String>[
                        if ((v.bedLabel ?? '').isNotEmpty) clt('cl_bed_n', <String, Object>{'bed': v.bedLabel!}),
                        if ((v.doctorName ?? '').isNotEmpty) v.doctorName!,
                        if (v.admittedAt != null) clt('cl_admitted_since', <String, Object>{'date': Formatters.dateTime(v.admittedAt)}),
                        clt('cl_nights_n', <String, Object>{'n': v.nightsUntil(now)}),
                        if (v.bedRate > 0) '${Formatters.money(v.bedRate)} / ${clt('cl_night')}',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: <Widget>[
                        OutlinedButton.icon(
                          onPressed: () => guard(() => clinicRepoOf(context).admittedToDoctor(v.id!)),
                          icon: const Icon(Icons.medical_services_outlined),
                          label: Text(clt('cl_round_to_doctor')),
                        ),
                        FilledButton.icon(
                          onPressed: () => guard(() async {
                            await clinicRepoOf(context).discharge(v.id!);
                            if (mounted) showAppSnackBar(context, clt('cl_discharged'), type: AppSnackType.success);
                          }),
                          icon: const Icon(Icons.exit_to_app),
                          label: Text(clt('cl_discharge')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
