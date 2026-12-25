import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/settings_repository.dart';
import '../domain/verticals/business_template.dart';
import '../l10n/app_strings.dart';
import '../l10n/extra_strings.dart';
import '../l10n/lan_strings.dart';
import '../l10n/relay_strings.dart';
import '../services/printing/printer_service.dart';
import '../services/platform/desktop_platform.dart';
import '../state/app_settings_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_palette.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/lan_settings_card.dart';
import '../widgets/relay_settings_card.dart';
import '../widgets/server_app_notice_card.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';
import '../widgets/sync_settings_card.dart';

class SystemSettingsScreen extends StatefulWidget {
  const SystemSettingsScreen({super.key});

  @override
  State<SystemSettingsScreen> createState() => _SystemSettingsScreenState();
}

class _SystemSettingsScreenState extends State<SystemSettingsScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _discountsEnabled = true;
  bool _printerEnabled = false;
  int _paperWidth = 80;
  final TextEditingController _appName = TextEditingController();
  final TextEditingController _currency = TextEditingController();
  final TextEditingController _taxRate = TextEditingController();
  final TextEditingController _monthly = TextEditingController();
  final TextEditingController _quarterly = TextEditingController();
  final TextEditingController _halfYear = TextEditingController();
  final TextEditingController _yearly = TextEditingController();
  final TextEditingController _salary = TextEditingController();
  final TextEditingController _minStock = TextEditingController();
  final TextEditingController _lateFee = TextEditingController();
  final TextEditingController _printerHost = TextEditingController();
  final TextEditingController _printerPort = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _appName.dispose();
    _currency.dispose();
    _taxRate.dispose();
    _monthly.dispose();
    _quarterly.dispose();
    _halfYear.dispose();
    _yearly.dispose();
    _salary.dispose();
    _minStock.dispose();
    _lateFee.dispose();
    _printerHost.dispose();
    _printerPort.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final repo = context.read<SettingsRepository>();
      final printerService = context.read<PrinterService>();
      final values = await repo.getAll();
      final printer = await printerService.loadConfig();
      if (!mounted) return;
      setState(() {
        _appName.text = values['app_name'] ?? '';
        _currency.text = values['currency'] ?? '';
        _taxRate.text = values['tax_rate'] ?? '15';
        _discountsEnabled = values['discounts_enabled'] != '0';
        _monthly.text = values['monthly_price'] ?? '';
        _quarterly.text = values['quarterly_price'] ?? '';
        _halfYear.text = values['half_year_price'] ?? '';
        _yearly.text = values['yearly_price'] ?? '';
        _salary.text = values['default_salary'] ?? '';
        _minStock.text = values['min_stock_alert'] ?? '';
        _lateFee.text = values['late_fee_percentage'] ?? '';
        _printerEnabled = printer.enabled;
        _printerHost.text = printer.host;
        _printerPort.text = '${printer.port}';
        _paperWidth = printer.paperWidthMm;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveGeneral() async {
    final strings = context.s;
    setState(() => _saving = true);
    try {
      await context.read<SettingsRepository>().setValues(<String, String>{
        'app_name': _appName.text.trim(),
        'currency': _currency.text.trim(),
        'tax_rate': _taxRate.text.trim(),
        'discounts_enabled': _discountsEnabled ? '1' : '0',
        'monthly_price': _monthly.text.trim(),
        'quarterly_price': _quarterly.text.trim(),
        'half_year_price': _halfYear.text.trim(),
        'yearly_price': _yearly.text.trim(),
        'default_salary': _salary.text.trim(),
        'min_stock_alert': _minStock.text.trim(),
        'late_fee_percentage': _lateFee.text.trim(),
      });
      if (!mounted) return;
      showAppSnackBar(context, strings.t('settings_saved'), type: AppSnackType.success);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _savePrinter() async {
    final strings = context.s;
    setState(() => _saving = true);
    try {
      await context.read<PrinterService>().saveConfig(
            enabled: _printerEnabled,
            host: _printerHost.text.trim(),
            port: int.tryParse(_printerPort.text.trim()) ?? 9100,
            paperWidthMm: _paperWidth,
          );
      if (!mounted) return;
      showAppSnackBar(context, strings.t('settings_saved'), type: AppSnackType.success);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final settings = context.watch<AppSettingsState>();
    if (_loading) return LoadingState(message: strings.t('loading'));
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        SectionHeader(title: strings.t('settings_appearance'), icon: Icons.palette_outlined),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(strings.t('settings_theme'), style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  ChoiceChip(
                    label: Text(strings.t('theme_system')),
                    selected: settings.themeMode == ThemeMode.system,
                    onSelected: (_) => settings.setThemeMode(ThemeMode.system),
                  ),
                  ChoiceChip(
                    label: Text(strings.t('theme_light')),
                    selected: settings.themeMode == ThemeMode.light,
                    onSelected: (_) => settings.setThemeMode(ThemeMode.light),
                  ),
                  ChoiceChip(
                    label: Text(strings.t('theme_dark')),
                    selected: settings.themeMode == ThemeMode.dark,
                    onSelected: (_) => settings.setThemeMode(ThemeMode.dark),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(strings.t('settings_palette'), style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final palette in AppPalette.values)
                    ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: palette.seed, radius: 8),
                      label: Text(settings.languageCode == 'en' ? palette.nameEn : palette.nameAr),
                      selected: settings.palette.id == palette.id,
                      onSelected: (_) => settings.setPalette(palette.id),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(strings.t('settings_language'), style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  ChoiceChip(
                    label: Text(strings.t('arabic')),
                    selected: settings.languageCode == 'ar',
                    onSelected: (_) => settings.setLocale('ar'),
                  ),
                  ChoiceChip(
                    label: Text(strings.t('english')),
                    selected: settings.languageCode == 'en',
                    onSelected: (_) => settings.setLocale('en'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(strings.t('settings_general'), style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final template in BusinessTemplate.all)
                    ChoiceChip(
                      avatar: Icon(template.icon, size: 18),
                      label: Text(template.label(settings.languageCode)),
                      selected: settings.business.id == template.id,
                      onSelected: (_) => settings.setBusiness(template.id),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                settings.business.description(settings.languageCode),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: strings.t('settings_general'), icon: Icons.tune),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            children: <Widget>[
              AppTextField(controller: _appName, label: strings.t('settings_store_name'), icon: Icons.store_outlined),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(child: AppTextField(controller: _currency, label: strings.t('settings_currency'), icon: Icons.attach_money)),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: AppTextField(controller: _taxRate, label: strings.t('settings_tax_rate'), icon: Icons.percent, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(strings.t('settings_discounts_enabled')),
                value: _discountsEnabled,
                onChanged: (value) => setState(() => _discountsEnabled = value),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: <Widget>[
                  Expanded(child: AppTextField(controller: _monthly, label: strings.t('settings_monthly_price'), keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: AppTextField(controller: _quarterly, label: strings.t('settings_quarterly_price'), keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(child: AppTextField(controller: _halfYear, label: strings.t('settings_half_price'), keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: AppTextField(controller: _yearly, label: strings.t('settings_yearly_price'), keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(child: AppTextField(controller: _salary, label: strings.t('settings_default_salary'), keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: AppTextField(controller: _minStock, label: strings.t('settings_min_stock_alert'), keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(controller: _lateFee, label: strings.t('settings_late_fee'), keyboardType: const TextInputType.numberWithOptions(decimal: true)),
              const SizedBox(height: AppSpacing.lg),
              AppPrimaryButton(
                label: strings.t('save'),
                icon: Icons.save_outlined,
                loading: _saving,
                expanded: true,
                onPressed: _saveGeneral,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: strings.t('print'), icon: Icons.print_outlined),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            children: <Widget>[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Thermal printer (ESC/POS / TCP 9100)'),
                value: _printerEnabled,
                onChanged: (value) => setState(() => _printerEnabled = value),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 2,
                    child: AppTextField(
                      controller: _printerHost,
                      label: 'Printer IP',
                      icon: Icons.lan_outlined,
                      enabled: _printerEnabled,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppTextField(
                      controller: _printerPort,
                      label: 'Port',
                      icon: Icons.settings_ethernet,
                      keyboardType: TextInputType.number,
                      enabled: _printerEnabled,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('58mm'),
                    selected: _paperWidth == 58,
                    onSelected: (_) => setState(() => _paperWidth = 58),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  ChoiceChip(
                    label: const Text('80mm'),
                    selected: _paperWidth == 80,
                    onSelected: (_) => setState(() => _paperWidth = 80),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              AppSecondaryButton(
                label: strings.t('save'),
                icon: Icons.save_outlined,
                onPressed: _saving ? null : _savePrinter,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: extraText(strings, 'sync_title'), icon: Icons.cloud_sync_outlined),
        const SizedBox(height: AppSpacing.sm),
        const SyncSettingsCard(),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: relayText(strings, 'relay_title'),
          icon: Icons.cell_tower_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        const RelaySettingsCard(),
        const SizedBox(height: AppSpacing.xl),
        if (isDesktopPlatform) ...<Widget>[
          SectionHeader(title: lanText(strings, 'lan_title'), icon: Icons.wifi_tethering),
          const SizedBox(height: AppSpacing.sm),
          const LanSettingsCard(),
        ] else ...<Widget>[
          SectionHeader(title: lanText(strings, 'lan_title'), icon: Icons.wifi_tethering),
          const SizedBox(height: AppSpacing.sm),
          const ServerAppNoticeCard(),
        ],
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
