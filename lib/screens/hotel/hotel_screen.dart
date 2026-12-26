import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/data_exception.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/hotel_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../l10n/hotel_strings.dart';
import '../../models/hotel.dart';
import '../../state/app_events.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/payment_method_dialog.dart';
import '../../widgets/surface_card.dart';

HotelRepository _repoOf(BuildContext context) =>
    HotelRepository(context.read<AppDatabase>(), context.read<SalesRepository>());

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// لوحة الغرف والحجوزات للفندق.
class HotelScreen extends StatefulWidget {
  const HotelScreen({super.key});

  @override
  State<HotelScreen> createState() => _HotelScreenState();
}

class _HotelScreenState extends State<HotelScreen> {
  List<HotelRoom> _rooms = const <HotelRoom>[];
  List<RoomBooking> _bookings = const <RoomBooking>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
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
      final repo = _repoOf(context);
      final rooms = await repo.rooms(branchId: branchId);
      final today = _today();
      final bookings = await repo.bookings(
        from: today,
        to: today.add(const Duration(days: 60)),
        branchId: branchId,
        openOnly: true,
      );
      if (mounted) {
        setState(() {
          _rooms = rooms;
          _bookings = bookings;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    try {
      await action();
      if (!mounted) return;
      if (done != null) showAppSnackBar(context, done, type: AppSnackType.success);
      await _load();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    }
  }

  Future<void> _editRoom([HotelRoom? room]) async {
    final saved = await showModalBottomSheet<HotelRoom>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RoomSheet(room: room),
    );
    if (saved == null || !mounted) return;
    final branchId = context.read<BranchState>().currentBranchId;
    await _run(() => _repoOf(context).saveRoom(HotelRoom(
          id: saved.id,
          branchId: branchId,
          number: saved.number,
          roomType: saved.roomType,
          rate: saved.rate,
          capacity: saved.capacity,
          status: saved.status,
        )));
  }

  Future<void> _newBooking([HotelRoom? room]) async {
    if (_rooms.isEmpty) return;
    final draft = await showModalBottomSheet<_BookingDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BookingSheet(rooms: _rooms.where((r) => r.inService).toList(), room: room),
    );
    if (draft == null || !mounted) return;
    await _run(
      () => _repoOf(context).book(
        roomId: draft.room.id!,
        guestName: draft.guest,
        guestPhone: draft.phone,
        guests: draft.guests,
        checkIn: draft.range.start,
        checkOut: draft.range.end,
        rate: draft.rate,
        source: draft.source,
        branchId: context.read<BranchState>().currentBranchId,
      ),
      done: hlt('hl_saved'),
    );
  }

  Future<void> _bookingAction(RoomBooking b, String action) async {
    final repo = _repoOf(context);
    switch (action) {
      case 'check_in':
        await _run(() => repo.setStatus(b.id!, BookingStatus.checkedIn));
      case 'check_out':
        final method = await showPaymentMethodDialog(context, hasCustomer: b.subscriberId != null);
        if (method == null || !mounted) return;
        await _run(
          () => repo.checkOut(b.id!, paymentMethod: method, paidAmount: method == 'credit' ? 0 : b.total),
          done: hlt('hl_checked_out_ok'),
        );
      case 'cancel':
        await _run(() => repo.setStatus(b.id!, BookingStatus.cancelled));
      case 'no_show':
        await _run(() => repo.setStatus(b.id!, BookingStatus.noShow));
      case 'dates':
        final range = await showDateRangePicker(
          context: context,
          initialDateRange: DateTimeRange(start: b.checkIn, end: b.checkOut),
          firstDate: DateTime(b.checkIn.year - 1),
          lastDate: DateTime(b.checkIn.year + 2),
        );
        if (range == null || !mounted) return;
        await _run(() => repo.changeDates(b.id!, checkIn: range.start, checkOut: range.end));
    }
  }

  RoomBooking? _currentFor(HotelRoom room) {
    final today = _today();
    for (final b in _bookings) {
      if (b.roomId != room.id) continue;
      if (!b.checkIn.isAfter(today) && b.checkOut.isAfter(today)) return b;
      if (b.status == BookingStatus.checkedIn) return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(hlt('hl_title')),
          actions: <Widget>[
            IconButton(
              tooltip: hlt('hl_add_room'),
              icon: const Icon(Icons.add_home_outlined),
              onPressed: () => _editRoom(),
            ),
          ],
          bottom: TabBar(tabs: <Widget>[Tab(text: hlt('hl_tab_board')), Tab(text: hlt('hl_tab_bookings'))]),
        ),
        floatingActionButton: _rooms.isEmpty
            ? null
            : FloatingActionButton.extended(
                onPressed: () => _newBooking(),
                icon: const Icon(Icons.add),
                label: Text(hlt('hl_new_booking')),
              ),
        body: _loading && _rooms.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(children: <Widget>[_board(context), _list(context)]),
      ),
    );
  }

  Widget _board(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    if (_rooms.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(hlt('hl_no_rooms'), textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(onPressed: () => _editRoom(), icon: const Icon(Icons.add), label: Text(hlt('hl_add_room'))),
            ],
          ),
        ),
      );
    }
    final today = _today();
    final occupied = _rooms.where((r) => _currentFor(r)?.status == BookingStatus.checkedIn).length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 96),
        children: <Widget>[
          Text(
            hlt('hl_today_summary', <String, Object>{'occupied': occupied, 'rooms': _rooms.length}),
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              for (final room in _rooms)
                Builder(builder: (context) {
                  final current = _currentFor(room);
                  final arriving = _bookings.any((b) => b.roomId == room.id && b.status == BookingStatus.booked && b.checkIn == today);
                  final leaving = current != null && current.checkOut == today.add(const Duration(days: 1));
                  final (Color tint, String label) = !room.inService
                      ? (colors.muted, hlt('hl_out_of_service'))
                      : current?.status == BookingStatus.checkedIn
                          ? (leaving ? colors.warning : colors.danger, leaving ? hlt('hl_leaving') : hlt('hl_occupied'))
                          : arriving
                              ? (colors.info, hlt('hl_arriving'))
                              : (colors.success, hlt('hl_free'));
                  return SizedBox(
                    width: 150,
                    child: SurfaceCard(
                      borderColor: tint,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      onTap: () {
                        if (current != null) {
                          _showBooking(current);
                        } else if (room.inService) {
                          _newBooking(room);
                        }
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(child: Text(room.number, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                              InkWell(
                                onTap: () => _editRoom(room),
                                child: const Icon(Icons.edit_outlined, size: 18),
                              ),
                            ],
                          ),
                          if (room.roomType != null) Text(room.roomType!, style: theme.textTheme.bodySmall),
                          Text(label, style: theme.textTheme.labelMedium?.copyWith(color: tint)),
                          if (current != null) Text(current.guestName, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context) {
    if (_bookings.isEmpty) return Center(child: Text(hlt('hl_no_bookings')));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 96),
        children: <Widget>[
          for (final b in _bookings)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: SurfaceCard(
                onTap: () => _showBooking(b),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('${hlt('hl_room')} ${b.roomNumber ?? ''} · ${b.guestName}', style: Theme.of(context).textTheme.titleSmall),
                          Text(
                            '${Formatters.date(b.checkIn)} → ${Formatters.date(b.checkOut)} · ${hlt('hl_nights', <String, Object>{'n': b.nights})} · ${Formatters.money(b.total)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(hlt('hl_status_${b.status}')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showBooking(RoomBooking b) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              title: Text('${hlt('hl_room')} ${b.roomNumber ?? ''} · ${b.guestName}'),
              subtitle: Text(
                '${Formatters.date(b.checkIn)} → ${Formatters.date(b.checkOut)} · ${hlt('hl_nights', <String, Object>{'n': b.nights})} · ${Formatters.money(b.total)}',
              ),
            ),
            if (b.status == BookingStatus.booked)
              ListTile(leading: const Icon(Icons.login), title: Text(hlt('hl_do_check_in')), onTap: () => Navigator.pop(context, 'check_in')),
            ListTile(leading: const Icon(Icons.logout), title: Text(hlt('hl_do_check_out')), onTap: () => Navigator.pop(context, 'check_out')),
            ListTile(leading: const Icon(Icons.date_range), title: Text(hlt('hl_change_dates')), onTap: () => Navigator.pop(context, 'dates')),
            if (b.status == BookingStatus.booked) ...<Widget>[
              ListTile(leading: const Icon(Icons.person_off_outlined), title: Text(hlt('hl_do_no_show')), onTap: () => Navigator.pop(context, 'no_show')),
              ListTile(leading: const Icon(Icons.cancel_outlined), title: Text(hlt('hl_do_cancel')), onTap: () => Navigator.pop(context, 'cancel')),
            ],
          ],
        ),
      ),
    );
    if (action != null && mounted) await _bookingAction(b, action);
  }
}

class _RoomSheet extends StatefulWidget {
  const _RoomSheet({this.room});
  final HotelRoom? room;

  @override
  State<_RoomSheet> createState() => _RoomSheetState();
}

class _RoomSheetState extends State<_RoomSheet> {
  late final _number = TextEditingController(text: widget.room?.number ?? '');
  late final _type = TextEditingController(text: widget.room?.roomType ?? '');
  late final _rate = TextEditingController(text: (widget.room?.rate ?? 0) > 0 ? Formatters.number(widget.room!.rate) : '');
  late final _capacity = TextEditingController(text: '${widget.room?.capacity ?? 2}');
  late bool _outOfService = widget.room?.status == RoomStatus.outOfService;

  @override
  void dispose() {
    for (final c in <TextEditingController>[_number, _type, _rate, _capacity]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(widget.room == null ? hlt('hl_add_room') : hlt('hl_edit_room'), style: Theme.of(context).textTheme.titleMedium),
          TextField(controller: _number, decoration: InputDecoration(labelText: hlt('hl_room_number'))),
          TextField(controller: _type, decoration: InputDecoration(labelText: hlt('hl_room_type'))),
          Row(
            children: <Widget>[
              Expanded(child: TextField(controller: _rate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: hlt('hl_room_rate')))),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: TextField(controller: _capacity, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hlt('hl_capacity')))),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(hlt('hl_out_of_service')),
            value: _outOfService,
            onChanged: (v) => setState(() => _outOfService = v),
          ),
          FilledButton(
            onPressed: () {
              if (_number.text.trim().isEmpty) return;
              Navigator.of(context).pop(HotelRoom(
                id: widget.room?.id,
                number: _number.text.trim(),
                roomType: _type.text.trim(),
                rate: double.tryParse(_rate.text.replaceAll(',', '.')) ?? 0,
                capacity: int.tryParse(_capacity.text.trim()) ?? 2,
                status: _outOfService ? RoomStatus.outOfService : RoomStatus.available,
              ));
            },
            child: Text(hlt('hl_confirm')),
          ),
        ],
      ),
    );
  }
}

class _BookingDraft {
  const _BookingDraft({
    required this.room,
    required this.guest,
    this.phone,
    required this.guests,
    required this.range,
    required this.rate,
    required this.source,
  });
  final HotelRoom room;
  final String guest;
  final String? phone;
  final int guests;
  final DateTimeRange range;
  final double rate;
  final String source;
}

class _BookingSheet extends StatefulWidget {
  const _BookingSheet({required this.rooms, this.room});
  final List<HotelRoom> rooms;
  final HotelRoom? room;

  @override
  State<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<_BookingSheet> {
  late HotelRoom? _room = widget.room ?? (widget.rooms.isEmpty ? null : widget.rooms.first);
  final _guest = TextEditingController();
  final _phone = TextEditingController();
  final _guests = TextEditingController(text: '1');
  late final _rate = TextEditingController(text: (_room?.rate ?? 0) > 0 ? Formatters.number(_room!.rate) : '');
  late DateTimeRange _range = DateTimeRange(start: _today(), end: _today().add(const Duration(days: 1)));
  String _source = 'phone';

  @override
  void dispose() {
    for (final c in <TextEditingController>[_guest, _phone, _guests, _rate]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nights = _range.end.difference(_range.start).inDays;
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
            Text(hlt('hl_new_booking'), style: Theme.of(context).textTheme.titleMedium),
            DropdownButtonFormField<int>(
              initialValue: _room?.id,
              decoration: InputDecoration(labelText: hlt('hl_room')),
              items: <DropdownMenuItem<int>>[
                for (final r in widget.rooms)
                  DropdownMenuItem<int>(value: r.id, child: Text(<String>[r.number, if (r.roomType != null) r.roomType!].join(' · '))),
              ],
              onChanged: (id) => setState(() {
                _room = widget.rooms.firstWhere((r) => r.id == id);
                if (_room!.rate > 0) _rate.text = Formatters.number(_room!.rate);
              }),
            ),
            TextField(controller: _guest, decoration: InputDecoration(labelText: hlt('hl_guest'))),
            TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: hlt('hl_phone'))),
            Row(
              children: <Widget>[
                Expanded(child: TextField(controller: _guests, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hlt('hl_guests')))),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: TextField(controller: _rate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: hlt('hl_rate')))),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              icon: const Icon(Icons.date_range),
              label: Text('${Formatters.date(_range.start)} → ${Formatters.date(_range.end)} · ${hlt('hl_nights', <String, Object>{'n': nights})}'),
              onPressed: () async {
                final picked = await showDateRangePicker(
                  context: context,
                  initialDateRange: _range,
                  firstDate: _today().subtract(const Duration(days: 30)),
                  lastDate: _today().add(const Duration(days: 730)),
                );
                if (picked != null) setState(() => _range = picked);
              },
            ),
            Wrap(
              spacing: AppSpacing.xs,
              children: <Widget>[
                for (final s in <String>['phone', 'walk_in', 'online'])
                  ChoiceChip(label: Text(hlt('hl_src_$s')), selected: _source == s, onSelected: (_) => setState(() => _source = s)),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () {
                if (_room == null || _guest.text.trim().isEmpty || nights < 1) return;
                Navigator.of(context).pop(_BookingDraft(
                  room: _room!,
                  guest: _guest.text.trim(),
                  phone: _phone.text.trim(),
                  guests: int.tryParse(_guests.text.trim()) ?? 1,
                  range: _range,
                  rate: double.tryParse(_rate.text.replaceAll(',', '.')) ?? 0,
                  source: _source,
                ));
              },
              child: Text(hlt('hl_save')),
            ),
          ],
        ),
      ),
    );
  }
}
