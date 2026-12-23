import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/printer_ble_strings.dart';
import '../services/printing/bluetooth_printer.dart';
import '../services/printing/printer_messages.dart';
import '../services/printing/printer_service.dart';
import '../services/printing/receipt_layout.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_card.dart';
import 'app_dropdown.dart';
import 'app_snackbar.dart';
import 'app_text_field.dart';
import 'primary_button.dart';
import 'secondary_button.dart';

/// بطاقة إعدادات الطابعة الحرارية: شبكة / بلوتوث / طباعة النظام + طباعة تجريبية.
class PrinterSettingsCard extends StatefulWidget {
  const PrinterSettingsCard({super.key});

  @override
  State<PrinterSettingsCard> createState() => _PrinterSettingsCardState();
}

class _PrinterSettingsCardState extends State<PrinterSettingsCard> {
  final TextEditingController _hostController = TextEditingController();
  final TextEditingController _portController = TextEditingController(text: '9100');
  bool _enabled = false;
  PrinterTransport _transport = PrinterTransport.network;
  int _paperWidth = 80;
  String _btAddress = '';
  String _btName = '';
  List<BluetoothPrinterDevice> _devices = <BluetoothPrinterDevice>[];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final config = await context.read<PrinterService>().loadConfig();
    if (!mounted) return;
    setState(() {
      _enabled = config.enabled;
      _transport = config.transport;
      _paperWidth = config.paperWidthMm;
      _hostController.text = config.host;
      _portController.text = '${config.port}';
      _btAddress = config.bluetoothAddress;
      _btName = config.bluetoothName;
      _loading = false;
    });
  }

  Future<void> _save() async {
    await context.read<PrinterService>().saveConfig(
          enabled: _enabled,
          transport: _transport,
          host: _hostController.text,
          port: int.tryParse(_portController.text.trim()) ?? 9100,
          paperWidthMm: _paperWidth,
          bluetoothAddress: _btAddress,
          bluetoothName: _btName,
        );
  }

  Future<void> _saveAndNotify() async {
    final strings = context.s;
    setState(() => _busy = true);
    await _save();
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnackBar(context, strings.t('printer_saved'), type: AppSnackType.success);
  }

  Future<void> _scanBluetooth() async {
    final strings = context.s;
    final service = context.read<PrinterService>();
    setState(() => _busy = true);
    final supported = await service.bluetooth.isSupported();
    if (!mounted) return;
    if (!supported) {
      setState(() => _busy = false);
      showAppSnackBar(context, printerMessage(strings, 'BLUETOOTH_UNSUPPORTED') ??
          strings.t('printer_bluetooth_unsupported'), type: AppSnackType.warning);
      return;
    }
    final result = await service.bluetooth.scanDevices();
    if (!mounted) return;
    if (result.hasError) {
      setState(() => _busy = false);
      showAppSnackBar(
        context,
        printerMessage(strings, result.errorCode) ?? strings.t('printer_bluetooth_failed'),
        type: AppSnackType.warning,
      );
      return;
    }
    final devices = result.devices;
    setState(() {
      _busy = false;
      _devices = devices;
      if (_btAddress.isEmpty && devices.isNotEmpty) {
        _btAddress = devices.first.address;
        _btName = devices.first.name;
      }
    });
    if (devices.isEmpty) {
      showAppSnackBar(context, strings.t('printer_no_bluetooth_devices'), type: AppSnackType.info);
    }
  }

  Future<void> _testPrint() async {
    final strings = context.s;
    final service = context.read<PrinterService>();
    await _save();
    if (!mounted) return;
    setState(() => _busy = true);
    final lines = <ReceiptLine>[
      ReceiptLine(strings.t('printer_test_line'), bold: true, align: ReceiptAlign.center, doubleHeight: true),
      const ReceiptLine('--------------------------------'),
      ReceiptLine(strings.t('app_name'), align: ReceiptAlign.center),
    ];
    final error = await service.printLines(lines);
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnackBar(
      context,
      error == null ? strings.t('printer_test_ok') : (printerMessage(strings, error) ?? strings.t('printer_connection_failed')),
      type: error == null ? AppSnackType.success : AppSnackType.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) {
      return AppCard(child: Text(strings.t('loading')));
    }
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(strings.t('printer_desc'), style: TextStyle(color: colors.muted)),
          const SizedBox(height: AppSpacing.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
            title: Text(strings.t('printer_enabled')),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppDropdownField<PrinterTransport>(
            value: _transport,
            label: strings.t('printer_transport'),
            icon: Icons.print_outlined,
            items: <DropdownMenuItem<PrinterTransport>>[
              DropdownMenuItem<PrinterTransport>(
                value: PrinterTransport.network,
                child: Text(strings.t('printer_transport_network')),
              ),
              DropdownMenuItem<PrinterTransport>(
                value: PrinterTransport.bluetooth,
                child: Text(strings.t('printer_transport_bluetooth')),
              ),
              DropdownMenuItem<PrinterTransport>(
                value: PrinterTransport.system,
                child: Text(strings.t('printer_transport_system')),
              ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _transport = value);
            },
          ),
          const SizedBox(height: AppSpacing.md),
          if (_transport == PrinterTransport.network) ...<Widget>[
            AppTextField(
              controller: _hostController,
              label: strings.t('printer_host'),
              hint: '192.168.1.50',
              icon: Icons.lan_outlined,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _portController,
              label: strings.t('printer_port'),
              icon: Icons.settings_ethernet,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (_transport == PrinterTransport.bluetooth) ...<Widget>[
            if (isIOS) ...<Widget>[
              Text(
                printerBleText(strings, 'printer_ble_hint'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            AppDropdownField<String>(
              value: _devices.any((d) => d.address == _btAddress) ? _btAddress : null,
              label: strings.t('printer_bluetooth_device'),
              icon: Icons.bluetooth,
              items: <DropdownMenuItem<String>>[
                if (_btAddress.isNotEmpty && !_devices.any((d) => d.address == _btAddress))
                  DropdownMenuItem<String>(
                    value: _btAddress,
                    child: Text(_btName.isEmpty ? _btAddress : '$_btName ($_btAddress)'),
                  ),
                for (final device in _devices)
                  DropdownMenuItem<String>(
                    value: device.address,
                    child: Text(device.name.isEmpty ? device.address : '${device.name} (${device.address})'),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                String name = _btName;
                for (final device in _devices) {
                  if (device.address == value) name = device.name;
                }
                setState(() {
                  _btAddress = value;
                  _btName = name;
                });
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            AppSecondaryButton(
              label: strings.t('printer_scan_bluetooth'),
              icon: Icons.bluetooth_searching,
              onPressed: _busy ? null : _scanBluetooth,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (_transport == PrinterTransport.system) ...<Widget>[
            Text(
              strings.t('printer_desc'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Text(strings.t('printer_paper_width'), style: TextStyle(color: colors.muted, fontSize: 12)),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              ChoiceChip(
                label: Text(strings.t('printer_paper_58')),
                selected: _paperWidth == 58,
                onSelected: (_) => setState(() => _paperWidth = 58),
              ),
              ChoiceChip(
                label: Text(strings.t('printer_paper_80')),
                selected: _paperWidth == 80,
                onSelected: (_) => setState(() => _paperWidth = 80),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              AppPrimaryButton(
                label: strings.t('printer_save'),
                icon: Icons.save_outlined,
                loading: _busy,
                onPressed: _saveAndNotify,
              ),
              AppSecondaryButton(
                label: strings.t('printer_test'),
                icon: Icons.print_outlined,
                onPressed: _busy ? null : _testPrint,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
