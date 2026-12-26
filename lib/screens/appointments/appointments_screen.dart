import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/data_exception.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/appointment_repository.dart';
import '../../data/repositories/employee_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/subscriber_repository.dart';
import '../../services/contact/contact_links.dart';
import '../../l10n/appointment_strings.dart';
import '../../models/appointment.dart';
import '../../models/employee.dart';
import '../../models/subscriber.dart';
import '../../state/app_events.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/payment_method_dialog.dart';
import '../../widgets/surface_card.dart';

/// مفتاح إعداد ساعات عمل الموظف اليومية (لمؤشر استغلال الوقت).
const String kApptStaffHoursSetting = 'appt_staff_hours';

/// جدول مواعيد اليوم: حجز، وصول، إنهاء بفاتورة، لم يحضر، إلغاء.
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  late DateTime _day;
  int? _staffFilter;
  List<Appointment> _items = const <Appointment>[];
  List<Employee> _staff = const <Employee>[];
  bool _loading = true;

  AppointmentRepository get _repo =>
      AppointmentRepository(context.read<AppDatabase>(), context.read<SalesRepository>());

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = DateTime(now.year, now.month, now.day);
    AppEvents.instance.addListener(_onData);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    AppEvents.instance.removeListener(_onData);
    super.dispose();
  }

  void _onData() {
    if (mounted && !_loading) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final staff = await context.read<EmployeeRepository>().list();
      final items = await _repo.list(
        from: _day,
        to: _day.add(const Duration(days: 1)),
        branchId: branchId,
        employeeId: _staffFilter,
      );
      if (!mounted) return;
      setState(() {
        _staff = staff.where((e) => e.isActive).toList();
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shiftDay(int delta) {
    setState(() => _day = _day.add(Duration(days: delta)));
    _load();
  }

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    try {
      await action();
      if (!mounted) return;
      if (done != null) showAppSnackBar(context, done, type: AppSnackType.success);
      await _load();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    }
  }

  Future<void> _openForm({Appointment? rebookFrom}) async {
    final draft = await showModalBottomSheet<_ApptDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AppointmentForm(
        day: _day,
        staff: _staff,
        rebookFrom: rebookFrom,
        subscribers: context.read<SubscriberRepository>(),
      ),
    );
    if (draft == null || !mounted) return;
    final branchId = context.read<BranchState>().currentBranchId;
    await _run(
      () => _repo.create(
        customerName: draft.customerName,
        customerPhone: draft.phone,
        subscriberId: draft.subscriberId,
        employeeId: draft.employee?.id,
        employeeName: draft.employee?.name,
        serviceName: draft.service,
        price: draft.price,
        start: draft.start,
        end: draft.start.add(Duration(minutes: draft.minutes)),
        source: draft.source,
        notes: draft.notes,
        branchId: branchId,
      ),
      done: apt('appt_saved'),
    );
  }

  Future<void> _reschedule(Appointment a) async {
    final picked = await _pickDateTime(context, a.startAt);
    if (picked == null || !mounted) return;
    await _run(() => _repo.reschedule(a.id!, start: picked, end: picked.add(a.duration)), done: apt('appt_saved'));
  }

  Future<void> _complete(Appointment a) async {
    var method = 'cash';
    if (a.price > 0) {
      final chosen = await showPaymentMethodDialog(context, hasCustomer: a.subscriberId != null);
      if (chosen == null || !mounted) return;
      method = chosen;
    }
    await _run(
      () => _repo.complete(a.id!, paymentMethod: method, paidAmount: method == 'credit' ? 0 : a.price),
      done: apt('appt_completed_ok'),
    );
  }

  /// تذكير العميل بموعده: بيفتح واتساب أو الرسائل على جهاز الموظف برسالة
  /// جاهزة، والموظف بيضغط إرسال بنفسه (من غير أي خدمة رسائل مدفوعة).
  Future<void> _remind(Appointment a, {required bool whatsapp}) async {
    final shop = await context.read<SettingsRepository>().getString('app_name');
    if (!mounted) return;
    final text = apt('appt_remind_text', <String, Object>{
      'name': a.customerName,
      'service': a.serviceName,
      'date': Formatters.date(a.startAt),
      'time': _hm(a.startAt),
      'shop': shop,
    }).trim();
    final uri = whatsapp ? whatsappMessageUri(a.customerPhone, text) : smsUri(a.customerPhone, text);
    var ok = false;
    if (uri != null) {
      try {
        ok = await launchUrl(Uri.parse(uri), mode: LaunchMode.externalApplication);
      } catch (_) {
        ok = false;
      }
    }
    if (!mounted) return;
    if (!ok) {
      showAppSnackBar(context, apt('appt_remind_failed'), type: AppSnackType.warning);
      return;
    }
    await _repo.markReminded(a.id!);
  }

  Future<void> _tomorrowReminders() async {
    final tomorrow = _today().add(const Duration(days: 1));
    final due = await _repo.dueReminders(tomorrow, branchId: context.read<BranchState>().currentBranchId);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(apt('appt_reminders'), style: Theme.of(sheet).textTheme.titleMedium),
                Text(apt('appt_reminders_hint'), style: Theme.of(sheet).textTheme.bodySmall),
                const SizedBox(height: AppSpacing.sm),
                if (due.isEmpty) Text(apt('appt_reminders_none')),
                for (final a in due)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${_hm(a.startAt)} · ${a.customerName}'),
                    subtitle: Text(a.serviceName),
                    trailing: Wrap(
                      children: <Widget>[
                        IconButton(
                          tooltip: apt('appt_remind_wa'),
                          icon: const Icon(Icons.chat_outlined),
                          onPressed: () async {
                            await _remind(a, whatsapp: true);
                            setSheet(() => due.remove(a));
                          },
                        ),
                        IconButton(
                          tooltip: apt('appt_remind_sms'),
                          icon: const Icon(Icons.sms_outlined),
                          onPressed: () async {
                            await _remind(a, whatsapp: false);
                            setSheet(() => due.remove(a));
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _delete(Appointment a) async {
    final ok = await showConfirmDialog(
      context,
      title: apt('appt_delete'),
      message: apt('appt_delete_confirm'),
      confirmLabel: apt('appt_delete'),
      cancelLabel: apt('appt_back'),
    );
    if (ok) await _run(() => _repo.delete(a.id!));
  }

  Future<void> _settings() async {
    final settings = context.read<SettingsRepository>();
    final current = await settings.getDouble(kApptStaffHoursSetting, fallback: 8);
    if (!mounted) return;
    final controller = TextEditingController(text: Formatters.number(current));
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(apt('appt_settings')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: apt('appt_staff_hours')),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(apt('appt_staff_hours_hint'), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(apt('appt_back'))),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(controller.text.trim().replaceAll(',', '.'));
              if (v != null && v > 0 && v <= 24) Navigator.of(context).pop(v);
            },
            child: Text(apt('appt_confirm')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null) await settings.setValue(kApptStaffHoursSetting, '$value');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = _items.where((a) => a.status == AppointmentStatus.completed).length;
    final open = _items.where((a) => a.isOpen).length;
    final today = DateTime.now();
    final isToday = _day.year == today.year && _day.month == today.month && _day.day == today.day;
    return AppPage(
      title: apt('appt_title'),
      actions: <Widget>[
        IconButton(tooltip: apt('appt_reminders'), icon: const Icon(Icons.notifications_active_outlined), onPressed: _tomorrowReminders),
        IconButton(tooltip: apt('appt_settings'), icon: const Icon(Icons.tune), onPressed: _settings),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: Text(apt('appt_new')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 96),
          children: <Widget>[
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
              child: Row(
                children: <Widget>[
                  IconButton(tooltip: apt('appt_prev_day'), icon: const Icon(Icons.chevron_left), onPressed: () => _shiftDay(-1)),
                  Expanded(
                    child: Text(
                      isToday ? '${apt('appt_today')} · ${Formatters.date(_day)}' : Formatters.date(_day),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(tooltip: apt('appt_next_day'), icon: const Icon(Icons.chevron_right), onPressed: () => _shiftDay(1)),
                ],
              ),
            ),
            if (_staff.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    ChoiceChip(
                      label: Text(apt('appt_all_staff')),
                      selected: _staffFilter == null,
                      onSelected: (_) {
                        setState(() => _staffFilter = null);
                        _load();
                      },
                    ),
                    for (final e in _staff)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: AppSpacing.xs),
                        child: ChoiceChip(
                          label: Text(e.name),
                          selected: _staffFilter == e.id,
                          onSelected: (_) {
                            setState(() => _staffFilter = e.id);
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              apt('appt_summary', <String, Object>{'n': _items.length, 'done': done, 'open': open}),
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).muted),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_loading && _items.isEmpty)
              const Padding(padding: EdgeInsets.all(AppSpacing.xxl), child: Center(child: CircularProgressIndicator()))
            else if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Center(child: Text(apt('appt_empty'))),
              )
            else
              for (final a in _items)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _AppointmentCard(
                    appointment: a,
                    onAction: (action) {
                      switch (action) {
                        case 'arrived':
                          _run(() => _repo.setStatus(a.id!, AppointmentStatus.arrived));
                        case 'complete':
                          _complete(a);
                        case 'no_show':
                          _run(() => _repo.setStatus(a.id!, AppointmentStatus.noShow));
                        case 'cancel':
                          _run(() => _repo.setStatus(a.id!, AppointmentStatus.cancelled));
                        case 'reschedule':
                          _reschedule(a);
                        case 'rebook':
                          _openForm(rebookFrom: a);
                        case 'delete':
                          _delete(a);
                        case 'remind_wa':
                          _remind(a, whatsapp: true);
                        case 'remind_sms':
                          _remind(a, whatsapp: false);
                      }
                    },
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

Future<DateTime?> _pickDateTime(BuildContext context, DateTime initial) async {
  final date = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(initial.year - 1),
    lastDate: DateTime(initial.year + 2),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({required this.appointment, required this.onAction});

  final Appointment appointment;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final a = appointment;
    final tint = switch (a.status) {
      AppointmentStatus.completed => colors.success,
      AppointmentStatus.arrived => colors.info,
      AppointmentStatus.cancelled => colors.muted,
      AppointmentStatus.noShow => colors.danger,
      _ => theme.colorScheme.primary,
    };
    return SurfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Column(
            children: <Widget>[
              Text(_hm(a.startAt), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(_hm(a.endAt), style: theme.textTheme.bodySmall?.copyWith(color: colors.muted)),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(a.customerName, style: theme.textTheme.titleSmall),
                Text(
                  <String>[
                    a.serviceName,
                    if (a.employeeName != null) a.employeeName!,
                    if (a.price > 0) Formatters.money(a.price),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Text(apt('appt_status_${a.status}'), style: theme.textTheme.labelSmall?.copyWith(color: tint)),
                ),
              ],
            ),
          ),
          if (a.isOpen)
            IconButton(
              tooltip: apt('appt_complete'),
              icon: Icon(Icons.check_circle_outline, color: colors.success),
              onPressed: () => onAction('complete'),
            ),
          PopupMenuButton<String>(
            onSelected: onAction,
            itemBuilder: (_) => <PopupMenuEntry<String>>[
              if (a.status == AppointmentStatus.booked)
                PopupMenuItem<String>(value: 'arrived', child: Text(apt('appt_mark_arrived'))),
              if (a.isOpen) ...<PopupMenuEntry<String>>[
                PopupMenuItem<String>(value: 'complete', child: Text(apt('appt_complete'))),
                PopupMenuItem<String>(value: 'reschedule', child: Text(apt('appt_edit_time'))),
                PopupMenuItem<String>(value: 'no_show', child: Text(apt('appt_mark_no_show'))),
                PopupMenuItem<String>(value: 'cancel', child: Text(apt('appt_cancel'))),
                if ((a.customerPhone ?? '').trim().isNotEmpty) ...<PopupMenuEntry<String>>[
                  PopupMenuItem<String>(value: 'remind_wa', child: Text(a.remindedAt == null ? apt('appt_remind_wa') : '${apt('appt_remind_wa')} ✓')),
                  PopupMenuItem<String>(value: 'remind_sms', child: Text(apt('appt_remind_sms'))),
                ],
              ],
              if (a.status == AppointmentStatus.completed)
                PopupMenuItem<String>(value: 'rebook', child: Text(apt('appt_rebook'))),
              if (a.saleId == null) PopupMenuItem<String>(value: 'delete', child: Text(apt('appt_delete'))),
            ],
          ),
        ],
      ),
    );
  }
}

class _ApptDraft {
  const _ApptDraft({
    required this.customerName,
    this.phone,
    this.subscriberId,
    this.employee,
    required this.service,
    required this.price,
    required this.start,
    required this.minutes,
    required this.source,
    this.notes,
  });

  final String customerName;
  final String? phone;
  final int? subscriberId;
  final Employee? employee;
  final String service;
  final double price;
  final DateTime start;
  final int minutes;
  final String source;
  final String? notes;
}

class _AppointmentForm extends StatefulWidget {
  const _AppointmentForm({required this.day, required this.staff, required this.subscribers, this.rebookFrom});

  final DateTime day;
  final List<Employee> staff;
  final SubscriberRepository subscribers;
  final Appointment? rebookFrom;

  @override
  State<_AppointmentForm> createState() => _AppointmentFormState();
}

class _AppointmentFormState extends State<_AppointmentForm> {
  final _customer = TextEditingController();
  final _phone = TextEditingController();
  final _service = TextEditingController();
  final _price = TextEditingController();
  final _minutes = TextEditingController(text: '30');
  final _notes = TextEditingController();
  int? _subscriberId;
  TextEditingController? _linked;
  Employee? _employee;
  String _source = AppointmentSource.phone;
  late DateTime _start;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final base = DateTime(widget.day.year, widget.day.month, widget.day.day, now.hour + 1);
    _start = base;
    final from = widget.rebookFrom;
    if (from != null) {
      _customer.text = from.customerName;
      _phone.text = from.customerPhone ?? '';
      _service.text = from.serviceName;
      _price.text = from.price > 0 ? Formatters.number(from.price) : '';
      _minutes.text = '${from.duration.inMinutes}';
      _subscriberId = from.subscriberId;
      _source = AppointmentSource.phone;
      for (final e in widget.staff) {
        if (e.id == from.employeeId) _employee = e;
      }
      final next = from.startAt.add(const Duration(days: 28));
      _start = DateTime(next.year, next.month, next.day, from.startAt.hour, from.startAt.minute);
    }
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_customer, _phone, _service, _price, _minutes, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final minutes = int.tryParse(_minutes.text.trim()) ?? 0;
    final price = double.tryParse(_price.text.trim().replaceAll(',', '.')) ?? 0;
    if (_customer.text.trim().isEmpty || _service.text.trim().isEmpty || minutes <= 0) return;
    Navigator.of(context).pop(_ApptDraft(
      customerName: _customer.text.trim(),
      phone: _phone.text.trim(),
      subscriberId: _subscriberId,
      employee: _employee,
      service: _service.text.trim(),
      price: price,
      start: _start,
      minutes: minutes,
      source: _source,
      notes: _notes.text.trim(),
    ));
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
            Text(widget.rebookFrom == null ? apt('appt_new') : apt('appt_rebook'), style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            Autocomplete<Subscriber>(
              displayStringForOption: (s) => s.name,
              initialValue: TextEditingValue(text: _customer.text),
              optionsBuilder: (value) async {
                if (value.text.trim().length < 2) return const <Subscriber>[];
                final found = await widget.subscribers.list(search: value.text);
                return found.take(8);
              },
              onSelected: (s) {
                _customer.text = s.name;
                _phone.text = s.phone ?? _phone.text;
                setState(() => _subscriberId = s.id);
              },
              fieldViewBuilder: (context, controller, focus, onSubmit) {
                if (!identical(_linked, controller)) {
                  _linked = controller;
                  controller.addListener(() {
                    if (_customer.text != controller.text) {
                      _customer.text = controller.text;
                      _subscriberId = null;
                    }
                  });
                }
                return TextField(
                  controller: controller,
                  focusNode: focus,
                  decoration: InputDecoration(labelText: apt('appt_customer')),
                );
              },
            ),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: apt('appt_phone')),
            ),
            TextField(controller: _service, decoration: InputDecoration(labelText: apt('appt_service'))),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: apt('appt_price')),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TextField(
                    controller: _minutes,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: apt('appt_duration')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<int?>(
              initialValue: _employee?.id,
              decoration: InputDecoration(labelText: apt('appt_staff')),
              items: <DropdownMenuItem<int?>>[
                DropdownMenuItem<int?>(value: null, child: Text(apt('appt_no_staff'))),
                for (final e in widget.staff) DropdownMenuItem<int?>(value: e.id, child: Text(e.name)),
              ],
              onChanged: (id) => setState(() {
                _employee = null;
                for (final e in widget.staff) {
                  if (e.id == id) _employee = e;
                }
              }),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text('${Formatters.date(_start)} · ${_hm(_start)}'),
              onPressed: () async {
                final picked = await _pickDateTime(context, _start);
                if (picked != null) setState(() => _start = picked);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(apt('appt_source'), style: theme.textTheme.labelMedium),
            Wrap(
              spacing: AppSpacing.xs,
              children: <Widget>[
                for (final s in AppointmentSource.all)
                  ChoiceChip(
                    label: Text(apt('appt_src_$s')),
                    selected: _source == s,
                    onSelected: (_) => setState(() => _source = s),
                  ),
              ],
            ),
            TextField(controller: _notes, decoration: InputDecoration(labelText: apt('appt_notes'))),
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: _submit, child: Text(apt('appt_save'))),
          ],
        ),
      ),
    );
  }
}
