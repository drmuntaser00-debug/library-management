import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/clinic_strings.dart';
import '../services/printing/printer_messages.dart';
import '../services/printing/printer_service.dart';
import '../services/printing/receipt_layout.dart';
import '../theme/app_spacing.dart';
import 'app_card.dart';
import 'app_snackbar.dart';

/// طابعة لكل قسم (المعمل، الصيدلية، الاستقبال، الطبيب) على تطبيق السيرفر:
/// أجهزة الموظفين بتبعت الطباعة للسيرفر، وهو يطبعها على طابعة القسم.
class StationPrintersCard extends StatefulWidget {
  const StationPrintersCard({super.key});

  @override
  State<StationPrintersCard> createState() => _StationPrintersCardState();
}

class _StationPrintersCardState extends State<StationPrintersCard> {
  final Map<String, TextEditingController> _host = <String, TextEditingController>{};
  final Map<String, TextEditingController> _port = <String, TextEditingController>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    for (final s in PrinterService.stations) {
      _host[s] = TextEditingController();
      _port[s] = TextEditingController(text: '9100');
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[..._host.values, ..._port.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final printer = context.read<PrinterService>();
    for (final s in PrinterService.stations) {
      final config = await printer.loadStationConfig(s);
      if (config != null) {
        _host[s]!.text = config.host;
        _port[s]!.text = '${config.port}';
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final printer = context.read<PrinterService>();
    for (final s in PrinterService.stations) {
      await printer.saveStationConfig(s, host: _host[s]!.text, port: int.tryParse(_port[s]!.text.trim()) ?? 9100);
    }
    if (mounted) showAppSnackBar(context, clt('cl_printer_saved'), type: AppSnackType.success);
  }

  Future<void> _test(String station) async {
    await _save();
    if (!mounted) return;
    final strings = context.s;
    final error = await context.read<PrinterService>().printLinesAt(station, <ReceiptLine>[
      ReceiptLine(clt('cl_printer_test_line', <String, Object>{'station': clt('cl_printer_$station')}), bold: true, align: ReceiptAlign.center),
    ]);
    if (!mounted) return;
    if (error != null) {
      showAppSnackBar(context, clt('cl_print_failed', <String, Object>{'error': printerMessage(strings, error) ?? error}), type: AppSnackType.warning);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const SizedBox.shrink();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(clt('cl_station_printers'), style: theme.textTheme.titleMedium),
          Text(clt('cl_station_printers_hint'), style: theme.textTheme.bodySmall),
          const SizedBox(height: AppSpacing.sm),
          for (final s in PrinterService.stations)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                children: <Widget>[
                  SizedBox(width: 90, child: Text(clt('cl_printer_$s'))),
                  Expanded(
                    child: TextField(
                      controller: _host[s],
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(labelText: clt('cl_printer_ip'), isDense: true),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  SizedBox(
                    width: 80,
                    child: TextField(
                      controller: _port[s],
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: clt('cl_printer_port'), isDense: true),
                    ),
                  ),
                  IconButton(tooltip: clt('cl_printer_test'), icon: const Icon(Icons.print_outlined), onPressed: () => _test(s)),
                ],
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(onPressed: _save, child: Text(MaterialLocalizations.of(context).saveButtonLabel)),
          ),
        ],
      ),
    );
  }
}
