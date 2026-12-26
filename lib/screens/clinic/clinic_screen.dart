import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/data_exception.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/appointment_repository.dart';
import '../../data/repositories/clinic_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/subscriber_repository.dart';
import '../../l10n/clinic_strings.dart';
import '../../models/appointment.dart';
import '../../models/clinic.dart';
import '../../models/subscriber.dart';
import '../../models/user.dart';
import '../../services/security/current_actor.dart';
import '../../services/security/permissions.dart';
import '../../state/app_events.dart';
import '../../state/auth_state.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/surface_card.dart';
import 'clinic_visit_screens.dart';

ClinicRepository clinicRepoOf(BuildContext context) =>
    ClinicRepository(context.read<AppDatabase>(), context.read<SalesRepository>());

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// المحطات اللي المستخدم يقدر يفتحها.
List<String> clinicTabsFor(User? user) => <String>[
      if (can(user, AppPermission.clinicQueue)) 'reception',
      if (can(user, AppPermission.viewMedical)) ClinicStation.doctor,
      if (can(user, AppPermission.labWork)) ClinicStation.lab,
      if (can(user, AppPermission.dispenseMedicine)) ClinicStation.pharmacy,
    ];

String _initialTab(User? user, List<String> tabs) {
  final preferred = switch (user?.role) {
    UserRole.doctor => ClinicStation.doctor,
    UserRole.lab_technician => ClinicStation.lab,
    UserRole.pharmacist => ClinicStation.pharmacy,
    _ => 'reception',
  };
  return tabs.contains(preferred) ? preferred : tabs.first;
}

/// مسار المرضى: تبويب لكل محطة مسموحة للمستخدم.
class ClinicScreen extends StatelessWidget {
  const ClinicScreen({super.key, this.only});

  /// محطة واحدة بس (الاستقبال أو الطبيب أو المعمل أو الصيدلية) لما القسم
  /// بيتفتح من القائمة لوحده.
  final String? only;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    final tabs = clinicTabsFor(user);
    if (tabs.isEmpty) return Center(child: Text(clt('cl_no_access')));
    final single = only;
    if (single != null) {
      if (!tabs.contains(single)) return Center(child: Text(clt('cl_no_access')));
      return single == 'reception' ? const _ReceptionTab() : _StationTab(station: single);
    }
    final initial = tabs.indexOf(_initialTab(user, tabs));
    return DefaultTabController(
      length: tabs.length,
      initialIndex: initial < 0 ? 0 : initial,
      child: Column(
        children: <Widget>[
          TabBar(
            isScrollable: tabs.length > 3,
            tabs: <Widget>[for (final t in tabs) Tab(text: clt('cl_tab_$t'))],
          ),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                for (final t in tabs)
                  if (t == 'reception') const _ReceptionTab() else _StationTab(station: t),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// محطة واحدة كصفحة لوحدها (من القائمة): الاستقبال أو الطبيب أو المعمل أو الصيدلية.
class ClinicStationPage extends StatelessWidget {
  const ClinicStationPage({super.key, required this.station});

  final String station;

  @override
  Widget build(BuildContext context) => AppPage(title: clt('cl_tab_$station'), body: ClinicScreen(only: station));
}

Widget clinicBadge(BuildContext context, String text, Color tint) => Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
      decoration: BoxDecoration(color: tint.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(AppSpacing.radiusSm)),
      child: Text(text, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: tint)),
    );

/// سطر مريض في أي طابور (رقم الدور، الاسم، العلامات، ووقت الانتظار).
class ClinicVisitTile extends StatelessWidget {
  const ClinicVisitTile({super.key, required this.visit, this.onTap, this.trailing, this.showStation = false});

  final ClinicVisit visit;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showStation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final waited = DateTime.now().difference(visit.stationSince).inMinutes;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: SurfaceCard(
        onTap: onTap,
        child: Row(
          children: <Widget>[
            CircleAvatar(
              backgroundColor: visit.urgent ? colors.danger : theme.colorScheme.primaryContainer,
              foregroundColor: visit.urgent ? Colors.white : theme.colorScheme.onPrimaryContainer,
              child: Text('${visit.ticket}'),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(visit.patientName, style: theme.textTheme.titleSmall),
                  Text(
                    <String>[
                      if (showStation) clt('cl_station_${visit.station}'),
                      if ((visit.doctorName ?? '').isNotEmpty) visit.doctorName!,
                      if (visit.bookedAt != null) clt('cl_booked_at', <String, Object>{'time': _hm(visit.bookedAt!)}),
                      clt('cl_arrived_at', <String, Object>{'time': _hm(visit.arrivedAt)}),
                      clt('cl_waiting_for', <String, Object>{'min': waited < 0 ? 0 : waited}),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: AppSpacing.xs,
                    children: <Widget>[
                      if (visit.urgent) clinicBadge(context, clt('cl_urgent'), colors.danger),
                      if (visit.returning) clinicBadge(context, clt('cl_returning'), colors.info),
                      if (visit.isCalled) clinicBadge(context, clt('cl_called'), colors.success),
                    ],
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

mixin _LiveData<T extends StatefulWidget> on State<T> {
  bool loading = true;

  Future<void> reload();

  @override
  void initState() {
    super.initState();
    AppEvents.instance.addListener(_onData);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reload();
    });
  }

  @override
  void dispose() {
    AppEvents.instance.removeListener(_onData);
    super.dispose();
  }

  void _onData() {
    if (mounted && !loading) reload();
  }

  Future<void> guard(Future<void> Function() action) async {
    try {
      await action();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    }
  }
}

// ---------------- الاستقبال ----------------

String _doctorLabel(DoctorProfile d, DateTime now) {
  final parts = <String>[d.name];
  if ((d.specialty ?? '').isNotEmpty) parts.add(d.specialty!);
  parts.add(d.presentOn(now) ? clt('cl_doctor_present') : (d.worksOn(now) ? clt('cl_doctor_absent') : clt('cl_doctor_day_off')));
  return parts.join(' · ');
}

/// تسجيل وصول مريض (من الاستقبال أو من سجل المرضى أو من موعد اليوم).
Future<ClinicVisit?> clinicCheckInFlow(BuildContext context, {Appointment? from, PatientRecord? patient}) async {
  final repo = clinicRepoOf(context);
  final doctors = await repo.doctorProfiles();
  final fee = await repo.defaultConsultFee();
  if (!context.mounted) return null;
  final draft = await showModalBottomSheet<_CheckInDraft>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _CheckInSheet(repo: repo, doctors: doctors, defaultFee: fee, from: from, patient: patient),
  );
  if (draft == null || !context.mounted) return null;
  try {
    var subscriberId = draft.subscriberId;
    if (subscriberId == null) {
      final p = await repo.registerPatient(
        name: draft.name,
        phone: draft.phone,
        source: draft.source,
        branchId: context.read<BranchState>().currentBranchId,
      );
      subscriberId = p.subscriberId;
    } else {
      await repo.ensurePatientFile(subscriberId, source: draft.source);
    }
    if (!context.mounted) return null;
    final visit = await repo.checkIn(
      patientName: draft.name,
      patientPhone: draft.phone,
      subscriberId: subscriberId,
      doctorId: draft.doctor?.userId,
      doctorName: draft.doctor?.name,
      appointmentId: from?.id,
      bookedAt: from?.startAt,
      urgent: draft.urgent,
      consultFee: draft.fee,
      visitType: draft.visitType,
      source: draft.source,
      branchId: context.read<BranchState>().currentBranchId,
    );
    if (context.mounted) {
      showAppSnackBar(context, clt('cl_ticket', <String, Object>{'n': visit.ticket}), type: AppSnackType.success);
    }
    return visit;
  } on DataException catch (e) {
    if (context.mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    return null;
  }
}

/// حجز موعد مع طبيب (المريض اتصل بالتليفون أو جه يحجز لبعدين).
Future<void> clinicBookFlow(BuildContext context, {PatientRecord? patient}) async {
  final repo = clinicRepoOf(context);
  final doctors = await repo.doctorProfiles();
  if (!context.mounted) return;
  if (doctors.isEmpty) {
    showAppSnackBar(context, clt('cl_no_doctors'), type: AppSnackType.info);
    return;
  }
  final draft = await showDialog<_BookDraft>(context: context, builder: (_) => _BookDialog(repo: repo, doctors: doctors, patient: patient));
  if (draft == null || !context.mounted) return;
  try {
    var p = draft.patient;
    p ??= await repo.registerPatient(
      name: draft.name,
      phone: draft.phone,
      source: PatientSource.phone,
      branchId: context.read<BranchState>().currentBranchId,
    );
    final fee = await repo.feeFor(draft.doctor.userId, draft.visitType);
    if (!context.mounted) return;
    await AppointmentRepository(context.read<AppDatabase>(), context.read<SalesRepository>()).create(
      customerName: p.name,
      customerPhone: p.phone,
      subscriberId: p.subscriberId,
      // في العيادة صاحب الموعد هو الطبيب (رقمه في المستخدمين).
      employeeId: draft.doctor.userId,
      employeeName: draft.doctor.name,
      serviceName: draft.visitType == ClinicVisitType.followup ? clt('cl_followup_line') : clt('cl_consult_line'),
      price: fee,
      start: draft.start,
      end: draft.start.add(Duration(minutes: draft.minutes)),
      source: 'phone',
      branchId: context.read<BranchState>().currentBranchId,
    );
    if (context.mounted) {
      showAppSnackBar(
        context,
        clt('cl_booked_ok', <String, Object>{'name': p.name, 'doctor': draft.doctor.name, 'time': Formatters.dateTime(draft.start)}),
        type: AppSnackType.success,
      );
    }
  } on DataException catch (e) {
    if (context.mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
  }
}

class _ReceptionTab extends StatefulWidget {
  const _ReceptionTab();

  @override
  State<_ReceptionTab> createState() => _ReceptionTabState();
}

class _ReceptionTabState extends State<_ReceptionTab> with _LiveData<_ReceptionTab> {
  List<ClinicVisit> _visits = const <ClinicVisit>[];
  List<ClinicVisit> _calls = const <ClinicVisit>[];

  @override
  Future<void> reload() async {
    loading = true;
    try {
      final repo = clinicRepoOf(context);
      final branch = context.read<BranchState>().currentBranchId;
      final all = await repo.openVisits(branchId: branch);
      final rule = await repo.queueRule();
      final calls = await repo.recentCalls(branchId: branch);
      final ordered = <ClinicVisit>[
        for (final s in ClinicStation.queues) ...ClinicRepository.sortQueue(all.where((v) => v.station == s).toList(), station: s, rule: rule),
        ...all.where((v) => v.station == ClinicStation.external),
        ...all.where((v) => v.station == ClinicStation.admitted),
      ];
      if (mounted) {
        setState(() {
          _visits = ordered;
          _calls = calls;
        });
      }
    } finally {
      loading = false;
    }
  }

  Future<void> _fromAppointment() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final appts = await AppointmentRepository(context.read<AppDatabase>(), context.read<SalesRepository>()).list(
      from: start,
      to: start.add(const Duration(days: 1)),
      branchId: context.read<BranchState>().currentBranchId,
    );
    final booked = appts.where((a) => a.status == AppointmentStatus.booked).toList();
    if (!mounted) return;
    if (booked.isEmpty) {
      showAppSnackBar(context, clt('cl_no_appts_today'), type: AppSnackType.info);
      return;
    }
    final picked = await showDialog<Appointment>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(clt('cl_check_in_appt')),
        children: <Widget>[
          for (final a in booked)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(a),
              child: Text(<String>[_hm(a.startAt), a.customerName, if ((a.employeeName ?? '').isNotEmpty) a.employeeName!].join(' · ')),
            ),
        ],
      ),
    );
    if (picked != null && mounted) await clinicCheckInFlow(context, from: picked);
  }

  Future<void> _externalBack(ClinicVisit v) async {
    final repo = clinicRepoOf(context);
    final tests = await repo.labOrders(v.id!);
    if (!mounted) return;
    final controllers = <int, TextEditingController>{for (final t in tests) t.id!: TextEditingController(text: t.result ?? '')};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(clt('cl_external_results_title', <String, Object>{'name': v.patientName})),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(clt('cl_external_results_hint'), style: Theme.of(context).textTheme.bodySmall),
                for (final t in tests)
                  TextField(controller: controllers[t.id!], maxLines: null, decoration: InputDecoration(labelText: t.testName)),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(clt('cl_back_to_doctor'))),
        ],
      ),
    );
    final results = <int, String>{for (final e in controllers.entries) e.key: e.value.text};
    for (final c in controllers.values) {
      c.dispose();
    }
    if (ok == true) {
      await guard(() async {
        await repo.externalResultsBack(v.id!, results: results);
        if (mounted) showAppSnackBar(context, clt('cl_back_to_doctor_done'), type: AppSnackType.success);
      });
    }
  }

  Future<void> _actions(ClinicVisit v) async {
    final repo = clinicRepoOf(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (v.station == ClinicStation.external)
              ListTile(
                leading: const Icon(Icons.assignment_return_outlined),
                title: Text(clt('cl_back_to_doctor')),
                subtitle: Text(clt('cl_external_results_hint')),
                onTap: () => Navigator.of(context).pop('external'),
              ),
            ListTile(
              leading: const Icon(Icons.priority_high),
              title: Text(v.urgent ? clt('cl_unmark_urgent') : clt('cl_mark_urgent')),
              subtitle: Text(clt('cl_urgent_hint')),
              onTap: () => Navigator.of(context).pop('urgent'),
            ),
            if (v.station == ClinicStation.doctor)
              ListTile(
                leading: const Icon(Icons.swap_horiz),
                title: Text(clt('cl_assign_doctor')),
                onTap: () => Navigator.of(context).pop('doctor'),
              ),
            ListTile(
              leading: Icon(Icons.cancel_outlined, color: AppColors.of(context).danger),
              title: Text(clt('cl_cancel_visit')),
              onTap: () => Navigator.of(context).pop('cancel'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'external':
        await _externalBack(v);
      case 'urgent':
        await guard(() => repo.setUrgent(v.id!, !v.urgent));
      case 'doctor':
        final doctors = await repo.doctors();
        if (!mounted) return;
        final picked = await _pickDoctor(context, doctors);
        if (picked == null) return;
        await guard(() => repo.assignDoctor(v.id!, doctorId: picked.id == 0 ? null : picked.id, doctorName: picked.id == 0 ? null : picked.name));
      case 'cancel':
        final ok = await showConfirmDialog(
          context,
          title: clt('cl_cancel_visit'),
          message: clt('cl_cancel_confirm', <String, Object>{'name': v.patientName}),
          confirmLabel: clt('cl_cancel_visit'),
          cancelLabel: MaterialLocalizations.of(context).cancelButtonLabel,
          danger: true,
        );
        if (ok) await guard(() => repo.cancel(v.id!));
    }
  }

  Future<void> _settings() async {
    final repo = clinicRepoOf(context);
    var rule = await repo.queueRule();
    final fee = await repo.defaultConsultFee();
    if (!mounted) return;
    final feeCtl = TextEditingController(text: fee == 0 ? '' : Formatters.number(fee));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(clt('cl_settings')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(clt('cl_queue_rule'), style: Theme.of(context).textTheme.titleSmall),
                RadioListTile<String>(
                  value: ClinicQueueRule.bookedTime,
                  groupValue: rule,
                  title: Text(clt('cl_rule_booked_time')),
                  subtitle: Text(clt('cl_rule_booked_time_hint')),
                  onChanged: (v) => setDialog(() => rule = v ?? rule),
                ),
                RadioListTile<String>(
                  value: ClinicQueueRule.arrival,
                  groupValue: rule,
                  title: Text(clt('cl_rule_arrival')),
                  onChanged: (v) => setDialog(() => rule = v ?? rule),
                ),
                TextField(
                  controller: feeCtl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: clt('cl_default_fee'), helperText: clt('cl_default_fee_hint')),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(MaterialLocalizations.of(context).okButtonLabel)),
          ],
        ),
      ),
    );
    final newFee = double.tryParse(feeCtl.text.trim().replaceAll(',', '.'));
    feeCtl.dispose();
    if (ok != true || !mounted) return;
    await repo.setQueueRule(rule);
    if (newFee != null && newFee >= 0 && mounted) {
      await context.read<SettingsRepository>().setValue(ClinicRepository.consultFeeSetting, '$newFee');
    }
    reload();
  }

  Widget _group(BuildContext context, String title, List<ClinicVisit> list, {String? hint}) {
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AppSpacing.md),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        if (hint != null) Text(hint, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        for (final v in list)
          ClinicVisitTile(
            visit: v,
            showStation: true,
            onTap: () => _actions(v),
            trailing: v.station == ClinicStation.external
                ? TextButton(onPressed: () => _externalBack(v), child: Text(clt('cl_enter_results')))
                : const Icon(Icons.more_vert),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final user = context.watch<AuthState>().currentUser;
    final canSettings = can(user, AppPermission.manageSettings);
    final counts = <String, int>{for (final s in ClinicStation.queues) s: _visits.where((v) => v.station == s).length};
    final returned = _visits.where((v) => v.station == ClinicStation.doctor && v.returning).toList();
    final external = _visits.where((v) => v.station == ClinicStation.external).toList();
    final admitted = _visits.where((v) => v.station == ClinicStation.admitted).toList();
    final rest = _visits.where((v) => !returned.contains(v) && !external.contains(v) && !admitted.contains(v)).toList();
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          if (_calls.isNotEmpty)
            SurfaceCard(
              color: colors.success.withValues(alpha: 0.10),
              borderColor: colors.success,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(Icons.campaign_outlined, color: colors.success),
                      const SizedBox(width: AppSpacing.sm),
                      Text(clt('cl_calls_title'), style: theme.textTheme.titleSmall?.copyWith(color: colors.success)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  for (final c in _calls.take(4))
                    Text(
                      clt('cl_call_line', <String, Object>{
                        'who': (c.calledBy ?? '').isNotEmpty ? c.calledBy! : clt('cl_station_${c.station}'),
                        'n': c.ticket,
                        'name': c.patientName,
                        'time': _hm(c.calledAt!),
                      }),
                      style: theme.textTheme.bodyMedium,
                    ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              FilledButton.icon(onPressed: () => clinicCheckInFlow(context), icon: const Icon(Icons.person_add_alt_1), label: Text(clt('cl_check_in'))),
              OutlinedButton.icon(onPressed: () => clinicBookFlow(context), icon: const Icon(Icons.phone_in_talk_outlined), label: Text(clt('cl_book_doctor'))),
              OutlinedButton.icon(onPressed: _fromAppointment, icon: const Icon(Icons.event_available), label: Text(clt('cl_check_in_appt'))),
              if (canSettings) IconButton(tooltip: clt('cl_settings'), onPressed: _settings, icon: const Icon(Icons.tune)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final s in ClinicStation.queues)
                Chip(label: Text('${clt('cl_station_$s')}: ${clt('cl_count_waiting', <String, Object>{'n': counts[s] ?? 0})}')),
              if (external.isNotEmpty) Chip(label: Text('${clt('cl_station_external')}: ${external.length}')),
              if (admitted.isNotEmpty) Chip(label: Text('${clt('cl_station_admitted')}: ${admitted.length}')),
            ],
          ),
          _group(context, clt('cl_group_returned'), returned, hint: clt('cl_group_returned_hint')),
          _group(context, clt('cl_group_external'), external, hint: clt('cl_group_external_hint')),
          _group(context, clt('cl_open_visits'), rest),
          _group(context, clt('cl_group_admitted'), admitted),
          if (_visits.isEmpty)
            Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(clt('cl_nobody_waiting')))),
        ],
      ),
    );
  }
}

Future<({int id, String name})?> _pickDoctor(BuildContext context, List<({int id, String name})> doctors) {
  return showDialog<({int id, String name})>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(clt('cl_pick_doctor')),
      children: <Widget>[
        SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop((id: 0, name: '')),
          child: Text(clt('cl_any_doctor')),
        ),
        for (final d in doctors)
          SimpleDialogOption(onPressed: () => Navigator.of(context).pop(d), child: Text(d.name)),
      ],
    ),
  );
}

class _CheckInDraft {
  const _CheckInDraft({
    required this.name,
    this.phone,
    this.subscriberId,
    this.doctor,
    required this.urgent,
    required this.fee,
    required this.visitType,
    required this.source,
  });

  final String name;
  final String? phone;
  final int? subscriberId;
  final DoctorProfile? doctor;
  final bool urgent;
  final double fee;
  final String visitType;
  final String source;
}

class _CheckInSheet extends StatefulWidget {
  const _CheckInSheet({required this.repo, required this.doctors, required this.defaultFee, this.from, this.patient});

  final ClinicRepository repo;
  final List<DoctorProfile> doctors;
  final double defaultFee;
  final Appointment? from;
  final PatientRecord? patient;

  @override
  State<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<_CheckInSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.patient?.name ?? widget.from?.customerName ?? '');
  late final TextEditingController _phone = TextEditingController(text: widget.patient?.phone ?? widget.from?.customerPhone ?? '');
  late final TextEditingController _fee = TextEditingController();
  late int? _subscriberId = widget.patient?.subscriberId ?? widget.from?.subscriberId;
  String? _fileNo;
  late int _doctorId = _initialDoctor();
  bool _urgent = false;
  String _visitType = ClinicVisitType.consult;
  late String _source = widget.from != null ? PatientSource.phone : PatientSource.walkIn;
  bool _feeTouched = false;

  int _initialDoctor() {
    final fromId = widget.from?.employeeId;
    if (fromId != null && widget.doctors.any((d) => d.userId == fromId)) return fromId;
    return 0;
  }

  DoctorProfile? get _doctor {
    for (final d in widget.doctors) {
      if (d.userId == _doctorId) return d;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _fileNo = widget.patient?.fileNo;
    if (widget.from != null && widget.from!.price > 0) {
      _fee.text = Formatters.number(widget.from!.price);
      _feeTouched = true;
    } else {
      _applyFee();
    }
  }

  void _applyFee() {
    if (_feeTouched) return;
    final d = _doctor;
    var fee = widget.defaultFee;
    if (d != null) {
      final own = _visitType == ClinicVisitType.followup ? d.followupFee : d.consultFee;
      if (own > 0) fee = own;
    }
    _fee.text = fee == 0 ? '' : Formatters.number(fee);
  }

  Future<void> _lookupPhone() async {
    if (_subscriberId != null && widget.patient != null) return;
    final found = await widget.repo.patientByPhone(_phone.text);
    if (!mounted) return;
    setState(() {
      if (found != null) {
        _name.text = found.name;
        _subscriberId = found.subscriberId;
        _fileNo = found.fileNo;
      } else if (_fileNo != null && widget.patient == null) {
        _subscriberId = null;
        _fileNo = null;
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(clt('cl_check_in'), style: theme.textTheme.titleMedium),
            Text(clt('cl_check_in_hint'), style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: clt('cl_phone'), helperText: clt('cl_phone_first_hint')),
              onChanged: (_) => _lookupPhone(),
            ),
            TextField(controller: _name, decoration: InputDecoration(labelText: clt('cl_patient_name'))),
            if (_fileNo != null && _fileNo!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(clt('cl_file_found', <String, Object>{'no': _fileNo!}), style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).info)),
              ),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<String>(
              segments: <ButtonSegment<String>>[
                ButtonSegment<String>(value: ClinicVisitType.consult, label: Text(clt('cl_type_consult'))),
                ButtonSegment<String>(value: ClinicVisitType.followup, label: Text(clt('cl_type_followup'))),
              ],
              selected: <String>{_visitType},
              onSelectionChanged: (v) => setState(() {
                _visitType = v.first;
                _applyFee();
              }),
            ),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<String>(
              segments: <ButtonSegment<String>>[
                for (final s in PatientSource.all) ButtonSegment<String>(value: s, label: Text(clt('cl_source_$s'))),
              ],
              selected: <String>{_source},
              onSelectionChanged: (v) => setState(() => _source = v.first),
            ),
            DropdownButtonFormField<int>(
              value: _doctorId,
              isExpanded: true,
              decoration: InputDecoration(labelText: clt('cl_doctor')),
              items: <DropdownMenuItem<int>>[
                DropdownMenuItem<int>(value: 0, child: Text(clt('cl_any_doctor'))),
                for (final d in widget.doctors) DropdownMenuItem<int>(value: d.userId, child: Text(_doctorLabel(d, now), overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() {
                _doctorId = v ?? 0;
                _applyFee();
              }),
            ),
            if (widget.doctors.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(clt('cl_no_doctors'), style: theme.textTheme.bodySmall),
              ),
            TextField(
              controller: _fee,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: clt('cl_consult_fee')),
              onChanged: (_) => _feeTouched = true,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _urgent,
              title: Text(clt('cl_urgent')),
              subtitle: Text(clt('cl_urgent_hint')),
              onChanged: (v) => setState(() => _urgent = v),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () {
                final name = _name.text.trim();
                if (name.isEmpty) return;
                final fee = double.tryParse(_fee.text.trim().replaceAll(',', '.')) ?? 0;
                Navigator.of(context).pop(_CheckInDraft(
                  name: name,
                  phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
                  subscriberId: _subscriberId,
                  doctor: _doctor,
                  urgent: _urgent,
                  fee: fee < 0 ? 0 : fee,
                  visitType: _visitType,
                  source: _source,
                ));
              },
              child: Text(clt('cl_check_in')),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookDraft {
  const _BookDraft({this.patient, required this.name, this.phone, required this.doctor, required this.start, required this.minutes, required this.visitType});

  final PatientRecord? patient;
  final String name;
  final String? phone;
  final DoctorProfile doctor;
  final DateTime start;
  final int minutes;
  final String visitType;
}

class _BookDialog extends StatefulWidget {
  const _BookDialog({required this.repo, required this.doctors, this.patient});

  final ClinicRepository repo;
  final List<DoctorProfile> doctors;
  final PatientRecord? patient;

  @override
  State<_BookDialog> createState() => _BookDialogState();
}

class _BookDialogState extends State<_BookDialog> {
  late final TextEditingController _phone = TextEditingController(text: widget.patient?.phone ?? '');
  late final TextEditingController _name = TextEditingController(text: widget.patient?.name ?? '');
  late PatientRecord? _patient = widget.patient;
  late DoctorProfile _doctor = widget.doctors.first;
  DateTime _day = DateTime.now();
  TimeOfDay? _time;
  int _minutes = 15;
  String _visitType = ClinicVisitType.consult;

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (widget.patient != null) return;
    final found = await widget.repo.patientByPhone(_phone.text);
    if (!mounted) return;
    setState(() {
      _patient = found;
      if (found != null) _name.text = found.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final shift = (_doctor.shiftStart ?? '').isNotEmpty ? clt('cl_shift_range', <String, Object>{'from': _doctor.shiftStart!, 'to': _doctor.shiftEnd ?? '--'}) : null;
    final worksThatDay = _doctor.worksOn(_day);
    return AlertDialog(
      title: Text(clt('cl_book_doctor')),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(clt('cl_book_doctor_hint'), style: theme.textTheme.bodySmall),
              TextField(
                controller: _phone,
                enabled: widget.patient == null,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: clt('cl_phone')),
                onChanged: (_) => _lookup(),
              ),
              TextField(controller: _name, enabled: _patient == null, decoration: InputDecoration(labelText: clt('cl_patient_name'))),
              if (_patient != null)
                Text(clt('cl_file_found', <String, Object>{'no': _patient!.fileNo}), style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).info)),
              DropdownButtonFormField<int>(
                value: _doctor.userId,
                isExpanded: true,
                decoration: InputDecoration(labelText: clt('cl_doctor')),
                items: <DropdownMenuItem<int>>[
                  for (final d in widget.doctors) DropdownMenuItem<int>(value: d.userId, child: Text(_doctorLabel(d, now), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _doctor = widget.doctors.firstWhere((d) => d.userId == v)),
              ),
              if (shift != null) Text(shift, style: theme.textTheme.bodySmall),
              SegmentedButton<String>(
                segments: <ButtonSegment<String>>[
                  ButtonSegment<String>(value: ClinicVisitType.consult, label: Text(clt('cl_type_consult'))),
                  ButtonSegment<String>(value: ClinicVisitType.followup, label: Text(clt('cl_type_followup'))),
                ],
                selected: <String>{_visitType},
                onSelectionChanged: (v) => setState(() => _visitType = v.first),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(clt('cl_book_day')),
                subtitle: Text(Formatters.date(_day)),
                trailing: const Icon(Icons.calendar_month_outlined),
                onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(now.year, now.month, now.day), lastDate: now.add(const Duration(days: 180)));
                  if (d != null) setState(() => _day = d);
                },
              ),
              if (!worksThatDay)
                Text(clt('cl_doctor_not_that_day'), style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).warning)),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(clt('cl_book_time')),
                subtitle: Text(_time == null ? clt('cl_pick_time') : _time!.format(context)),
                trailing: const Icon(Icons.schedule),
                onTap: () async {
                  final parts = (_doctor.shiftStart ?? '09:00').split(':');
                  final t = await showTimePicker(
                    context: context,
                    initialTime: _time ?? TimeOfDay(hour: int.tryParse(parts.first) ?? 9, minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0),
                  );
                  if (t != null) setState(() => _time = t);
                },
              ),
              DropdownButtonFormField<int>(
                value: _minutes,
                decoration: InputDecoration(labelText: clt('cl_book_length')),
                items: <DropdownMenuItem<int>>[
                  for (final m in const <int>[10, 15, 20, 30, 45, 60]) DropdownMenuItem<int>(value: m, child: Text(clt('cl_minutes_n', <String, Object>{'n': m}))),
                ],
                onChanged: (v) => setState(() => _minutes = v ?? 15),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(
          onPressed: () {
            if (_time == null || (_patient == null && _name.text.trim().isEmpty)) return;
            Navigator.of(context).pop(_BookDraft(
              patient: _patient,
              name: _name.text.trim(),
              phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
              doctor: _doctor,
              start: DateTime(_day.year, _day.month, _day.day, _time!.hour, _time!.minute),
              minutes: _minutes,
              visitType: _visitType,
            ));
          },
          child: Text(clt('cl_book')),
        ),
      ],
    );
  }
}

// ---------------- الطبيب / المعمل / الصيدلية ----------------

class _StationTab extends StatefulWidget {
  const _StationTab({required this.station});

  final String station;

  @override
  State<_StationTab> createState() => _StationTabState();
}

class _StationTabState extends State<_StationTab> with _LiveData<_StationTab> {
  List<ClinicVisit> _queue = const <ClinicVisit>[];
  List<({int id, String name})> _doctors = const <({int id, String name})>[];

  /// الطبيب اللي الطابور بتاعه معروض (المستخدم نفسه لو هو طبيب).
  int? _doctorId;

  /// بيانات الطبيب لو المستخدم نفسه طبيب (عشان تسجيل حضور الشيفت).
  DoctorProfile? _me;

  bool get _isDoctorStation => widget.station == ClinicStation.doctor;

  @override
  Future<void> reload() async {
    loading = true;
    try {
      final repo = clinicRepoOf(context);
      final user = context.read<AuthState>().currentUser;
      if (_isDoctorStation && _doctors.isEmpty) {
        _doctors = await repo.doctors();
        if (user?.role == UserRole.doctor) _doctorId = user?.id;
      }
      if (_isDoctorStation && user?.role == UserRole.doctor && user?.id != null) {
        _me = await repo.doctorProfile(user!.id!);
      }
      final list = await repo.queue(
        widget.station,
        doctorId: _isDoctorStation ? _doctorId : null,
        branchId: mounted ? context.read<BranchState>().currentBranchId : null,
      );
      if (mounted) setState(() => _queue = list);
    } finally {
      loading = false;
    }
  }

  String? get _doctorName {
    for (final d in _doctors) {
      if (d.id == _doctorId) return d.name;
    }
    final user = context.read<AuthState>().currentUser;
    if (user != null && user.id == _doctorId) return CurrentActor.resolveName(user);
    return null;
  }

  /// اللي بينادي (بيظهر في الاستقبال: «د. فلان نادى رقم 5»).
  String get _caller {
    if (_isDoctorStation) {
      final name = _doctorName;
      if (name != null && name.isNotEmpty) return name;
    }
    return clt('cl_tab_${widget.station}');
  }

  Future<void> _callNext() async {
    await guard(() async {
      final next = await clinicRepoOf(context).callNext(
        widget.station,
        doctorId: _isDoctorStation ? _doctorId : null,
        branchId: context.read<BranchState>().currentBranchId,
        calledBy: _caller,
        doctorName: _doctorName,
      );
      if (!mounted) return;
      if (next == null) {
        showAppSnackBar(context, clt('cl_nobody_waiting'), type: AppSnackType.info);
      } else {
        showAppSnackBar(context, clt('cl_next_called', <String, Object>{'n': next.ticket}), type: AppSnackType.success);
      }
    });
  }

  Future<void> _open(ClinicVisit v) async {
    final repo = clinicRepoOf(context);
    if (!v.isCalled) await guard(() => repo.call(v.id!, calledBy: _caller));
    if (!mounted) return;
    final Widget page = switch (widget.station) {
      ClinicStation.doctor => ConsultScreen(visitId: v.id!, doctorId: _doctorId, doctorName: _doctorName),
      ClinicStation.lab => LabVisitScreen(visitId: v.id!),
      _ => PharmacyVisitScreen(visitId: v.id!),
    };
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    final pickDoctor = _isDoctorStation && user?.role != UserRole.doctor;
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          if (_me != null && !_me!.presentOn(DateTime.now()))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: SurfaceCard(
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.schedule),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        (_me!.shiftStart ?? '').isEmpty
                            ? clt('cl_doctor_not_checked_in')
                            : clt('cl_doctor_shift_starts', <String, Object>{'time': _me!.shiftStart!}),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: () => guard(() async {
                        await clinicRepoOf(context).doctorCheck(_me!.userId, checkIn: true);
                        await reload();
                      }),
                      child: Text(clt('cl_doctor_check_in')),
                    ),
                  ],
                ),
              ),
            ),
          if (pickDoctor)
            DropdownButtonFormField<int>(
              value: _doctorId ?? 0,
              decoration: InputDecoration(labelText: clt('cl_doctor')),
              items: <DropdownMenuItem<int>>[
                DropdownMenuItem<int>(value: 0, child: Text(clt('cl_any_doctor'))),
                for (final d in _doctors) DropdownMenuItem<int>(value: d.id, child: Text(d.name)),
              ],
              onChanged: (v) {
                setState(() => _doctorId = (v == null || v == 0) ? null : v);
                reload();
              },
            ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(child: Text(clt('cl_count_waiting', <String, Object>{'n': _queue.length}), style: Theme.of(context).textTheme.titleMedium)),
              FilledButton.icon(onPressed: _callNext, icon: const Icon(Icons.campaign_outlined), label: Text(clt('cl_call_next'))),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (_queue.isEmpty)
            Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(clt('cl_nobody_waiting'))))
          else
            for (final v in _queue)
              ClinicVisitTile(
                visit: v,
                onTap: () => _open(v),
                trailing: TextButton(onPressed: () => _open(v), child: Text(v.isCalled ? clt('cl_open') : clt('cl_call'))),
              ),
        ],
      ),
    );
  }
}
