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
  const ClinicScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    final tabs = clinicTabsFor(user);
    if (tabs.isEmpty) return Center(child: Text(clt('cl_no_access')));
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

class _ReceptionTab extends StatefulWidget {
  const _ReceptionTab();

  @override
  State<_ReceptionTab> createState() => _ReceptionTabState();
}

class _ReceptionTabState extends State<_ReceptionTab> with _LiveData<_ReceptionTab> {
  List<ClinicVisit> _visits = const <ClinicVisit>[];

  @override
  Future<void> reload() async {
    loading = true;
    try {
      final repo = clinicRepoOf(context);
      final branch = context.read<BranchState>().currentBranchId;
      final all = await repo.openVisits(branchId: branch);
      final rule = await repo.queueRule();
      final ordered = <ClinicVisit>[
        for (final s in ClinicStation.queues) ...ClinicRepository.sortQueue(all.where((v) => v.station == s).toList(), station: s, rule: rule),
      ];
      if (mounted) setState(() => _visits = ordered);
    } finally {
      loading = false;
    }
  }

  Future<void> _checkIn({Appointment? from}) async {
    final repo = clinicRepoOf(context);
    final doctors = await repo.doctors();
    final fee = await repo.defaultConsultFee();
    if (!mounted) return;
    final draft = await showModalBottomSheet<_CheckInDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CheckInSheet(
        doctors: doctors,
        defaultFee: fee,
        subscribers: context.read<SubscriberRepository>(),
        from: from,
      ),
    );
    if (draft == null || !mounted) return;
    await guard(() async {
      final visit = await repo.checkIn(
        patientName: draft.name,
        patientPhone: draft.phone,
        subscriberId: draft.subscriberId,
        doctorId: draft.doctor?.id,
        doctorName: draft.doctor?.name,
        appointmentId: from?.id,
        bookedAt: from?.startAt,
        urgent: draft.urgent,
        consultFee: draft.fee,
        branchId: context.read<BranchState>().currentBranchId,
      );
      if (mounted) {
        showAppSnackBar(context, clt('cl_ticket', <String, Object>{'n': visit.ticket}), type: AppSnackType.success);
      }
    });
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
              child: Text('${_hm(a.startAt)} · ${a.customerName}'),
            ),
        ],
      ),
    );
    if (picked != null && mounted) await _checkIn(from: picked);
  }

  Future<void> _actions(ClinicVisit v) async {
    final repo = clinicRepoOf(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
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
                  decoration: InputDecoration(labelText: clt('cl_default_fee')),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = context.watch<AuthState>().currentUser;
    final canSettings = can(user, AppPermission.manageSettings);
    final counts = <String, int>{for (final s in ClinicStation.queues) s: _visits.where((v) => v.station == s).length};
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              FilledButton.icon(onPressed: () => _checkIn(), icon: const Icon(Icons.person_add_alt_1), label: Text(clt('cl_check_in'))),
              OutlinedButton.icon(onPressed: _fromAppointment, icon: const Icon(Icons.event_available), label: Text(clt('cl_check_in_appt'))),
              if (canSettings)
                IconButton(tooltip: clt('cl_settings'), onPressed: _settings, icon: const Icon(Icons.tune)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final s in ClinicStation.queues)
                Chip(label: Text('${clt('cl_station_$s')}: ${clt('cl_count_waiting', <String, Object>{'n': counts[s] ?? 0})}')),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(clt('cl_open_visits'), style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          if (_visits.isEmpty)
            Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(clt('cl_nobody_waiting'))))
          else
            for (final v in _visits)
              ClinicVisitTile(
                visit: v,
                showStation: true,
                onTap: () => _actions(v),
                trailing: const Icon(Icons.more_vert),
              ),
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
  const _CheckInDraft({required this.name, this.phone, this.subscriberId, this.doctor, required this.urgent, required this.fee});

  final String name;
  final String? phone;
  final int? subscriberId;
  final ({int id, String name})? doctor;
  final bool urgent;
  final double fee;
}

class _CheckInSheet extends StatefulWidget {
  const _CheckInSheet({required this.doctors, required this.defaultFee, required this.subscribers, this.from});

  final List<({int id, String name})> doctors;
  final double defaultFee;
  final SubscriberRepository subscribers;
  final Appointment? from;

  @override
  State<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<_CheckInSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.from?.customerName ?? '');
  late final TextEditingController _phone = TextEditingController(text: widget.from?.customerPhone ?? '');
  late final TextEditingController _fee = TextEditingController(
    text: (widget.from != null && widget.from!.price > 0)
        ? Formatters.number(widget.from!.price)
        : (widget.defaultFee == 0 ? '' : Formatters.number(widget.defaultFee)),
  );
  late int? _subscriberId = widget.from?.subscriberId;
  int _doctorId = 0;
  bool _urgent = false;
  TextEditingController? _linked;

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
            const SizedBox(height: AppSpacing.md),
            Autocomplete<Subscriber>(
              displayStringForOption: (s) => s.name,
              initialValue: TextEditingValue(text: _name.text),
              optionsBuilder: (value) async {
                if (value.text.trim().length < 2) return const <Subscriber>[];
                final found = await widget.subscribers.list(search: value.text);
                return found.take(8);
              },
              onSelected: (s) {
                _name.text = s.name;
                _phone.text = s.phone ?? _phone.text;
                setState(() => _subscriberId = s.id);
              },
              fieldViewBuilder: (context, controller, focus, onSubmit) {
                if (!identical(_linked, controller)) {
                  _linked = controller;
                  controller.addListener(() {
                    if (_name.text != controller.text) {
                      _name.text = controller.text;
                      _subscriberId = null;
                    }
                  });
                }
                return TextField(controller: controller, focusNode: focus, decoration: InputDecoration(labelText: clt('cl_patient_name')));
              },
            ),
            TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: clt('cl_phone'))),
            DropdownButtonFormField<int>(
              value: _doctorId,
              decoration: InputDecoration(labelText: clt('cl_doctor')),
              items: <DropdownMenuItem<int>>[
                DropdownMenuItem<int>(value: 0, child: Text(clt('cl_any_doctor'))),
                for (final d in widget.doctors) DropdownMenuItem<int>(value: d.id, child: Text(d.name)),
              ],
              onChanged: (v) => setState(() => _doctorId = v ?? 0),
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
                ({int id, String name})? doctor;
                for (final d in widget.doctors) {
                  if (d.id == _doctorId) doctor = d;
                }
                Navigator.of(context).pop(_CheckInDraft(
                  name: name,
                  phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
                  subscriberId: _subscriberId,
                  doctor: doctor,
                  urgent: _urgent,
                  fee: fee < 0 ? 0 : fee,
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

  Future<void> _callNext() async {
    await guard(() async {
      final next = await clinicRepoOf(context).callNext(
        widget.station,
        doctorId: _isDoctorStation ? _doctorId : null,
        branchId: context.read<BranchState>().currentBranchId,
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
    if (!v.isCalled) await guard(() => repo.call(v.id!));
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
