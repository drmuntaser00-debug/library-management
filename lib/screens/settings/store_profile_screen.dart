import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/store_profile_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/settings_hub_strings.dart';
import '../../models/store_profile.dart';
import '../../state/app_events.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/section_header.dart';

/// شاشة بيانات المتجر والفاتورة: الاسم والشعار والضرائب والإيصال وتقريب النقد.
class StoreProfileScreen extends StatefulWidget {
  const StoreProfileScreen({super.key});

  @override
  State<StoreProfileScreen> createState() => _StoreProfileScreenState();
}

class _StoreProfileScreenState extends State<StoreProfileScreen> {
  late final StoreProfileRepository _repository;
  bool _loading = true;
  bool _saving = false;

  final TextEditingController _name = TextEditingController();
  final TextEditingController _logo = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _taxNumber = TextEditingController();
  final TextEditingController _currency = TextEditingController();
  final TextEditingController _receiptHeader = TextEditingController();
  final TextEditingController _receiptFooter = TextEditingController();
  final TextEditingController _taxRate = TextEditingController();
  final TextEditingController _maxDiscount = TextEditingController();
  final TextEditingController _salary = TextEditingController();
  final TextEditingController _categories = TextEditingController();
  double _cashRounding = 0;
  String _weightUnit = 'kg';
  int _fiscalMonth = 1;

  @override
  void initState() {
    super.initState();
    _repository = StoreProfileRepository(context.read<AppDatabase>());
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _logo.dispose();
    _phone.dispose();
    _address.dispose();
    _taxNumber.dispose();
    _currency.dispose();
    _receiptHeader.dispose();
    _receiptFooter.dispose();
    _taxRate.dispose();
    _maxDiscount.dispose();
    _salary.dispose();
    _categories.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final profile = await _repository.load();
    if (!mounted) return;
    _fill(profile);
    setState(() => _loading = false);
  }

  void _fill(StoreProfile profile) {
    _name.text = profile.name;
    _logo.text = profile.logoPath;
    _phone.text = profile.phone;
    _address.text = profile.address;
    _taxNumber.text = profile.taxNumber;
    _currency.text = profile.currency;
    _receiptHeader.text = profile.receiptHeader;
    _receiptFooter.text = profile.receiptFooter;
    _taxRate.text = _trimNumber(profile.defaultTaxRate);
    _maxDiscount.text = _trimNumber(profile.maxDiscountPercent);
    _salary.text = _trimNumber(profile.defaultSalary);
    _categories.text = profile.expenseCategories.join('، ');
    _cashRounding = profile.cashRounding;
    _weightUnit = profile.weightUnit;
    _fiscalMonth = profile.fiscalYearStartMonth;
  }

  String _trimNumber(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toString();
  }

  Future<void> _save() async {
    final strings = context.s;
    setState(() => _saving = true);
    final categories = _categories.text
        .split(RegExp(r'[,،\n]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final profile = StoreProfile(
      name: _name.text.trim(),
      logoPath: _logo.text.trim(),
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      taxNumber: _taxNumber.text.trim(),
      currency: _currency.text.trim().isEmpty ? 'جنيه' : _currency.text.trim(),
      receiptHeader: _receiptHeader.text.trim(),
      receiptFooter: _receiptFooter.text.trim(),
      cashRounding: _cashRounding,
      maxDiscountPercent: double.tryParse(_maxDiscount.text.trim()) ?? 100,
      weightUnit: _weightUnit,
      fiscalYearStartMonth: _fiscalMonth,
      expenseCategories: categories,
      defaultSalary: double.tryParse(_salary.text.trim()) ?? 0,
      defaultTaxRate: double.tryParse(_taxRate.text.trim()) ?? 15,
    );
    try {
      await _repository.save(profile);
      AppEvents.instance.notifyDataChanged('settings');
      if (mounted) {
        showAppSnackBar(context, hubText(strings, 'sp_saved'), type: AppSnackType.success);
      }
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _roundingLabel(BuildContext context, double value) {
    final strings = context.s;
    if (value == 0) return hubText(strings, 'sp_no_rounding');
    return value == value.roundToDouble() ? '${value.round()}' : '$value';
  }

  String _monthLabel(BuildContext context, int month) {
    final strings = context.s;
    final isEn = strings == AppStringsEn;
    const arMonths = <String>[
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
    ];
    const enMonths = <String>[
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return isEn ? enMonths[month - 1] : arMonths[month - 1];
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    if (_loading) return AppPage(title: hubText(strings, 'sp_title'), body: LoadingState(message: strings.t('loading')));
    return AppPage(
      title: hubText(strings, 'sp_title'),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          SectionHeader(title: hubText(strings, 'sp_store_section'), icon: Icons.store_outlined),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              children: <Widget>[
                AppTextField(controller: _name, label: hubText(strings, 'sp_name'), icon: Icons.store_mall_directory_outlined),
                const SizedBox(height: AppSpacing.md),
                AppTextField(controller: _logo, label: hubText(strings, 'sp_logo'), icon: Icons.image_outlined),
                const SizedBox(height: AppSpacing.md),
                AppTextField(controller: _phone, label: hubText(strings, 'sp_phone'), icon: Icons.phone_outlined, keyboardType: TextInputType.phone),
                const SizedBox(height: AppSpacing.md),
                AppTextField(controller: _address, label: hubText(strings, 'sp_address'), icon: Icons.location_on_outlined),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(child: AppTextField(controller: _taxNumber, label: hubText(strings, 'sp_tax_number'), icon: Icons.receipt_long_outlined)),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: AppTextField(controller: _currency, label: hubText(strings, 'sp_currency'), icon: Icons.attach_money)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: hubText(strings, 'sp_pos_section'), icon: Icons.point_of_sale_outlined),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppTextField(controller: _receiptHeader, label: hubText(strings, 'sp_receipt_header'), icon: Icons.vertical_align_top_outlined),
                const SizedBox(height: AppSpacing.md),
                AppTextField(controller: _receiptFooter, label: hubText(strings, 'sp_receipt_footer'), icon: Icons.vertical_align_bottom_outlined),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(child: AppTextField(controller: _taxRate, label: hubText(strings, 'sp_tax_rate'), icon: Icons.percent, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: AppTextField(controller: _maxDiscount, label: hubText(strings, 'sp_max_discount'), icon: Icons.discount_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<double>(
                  value: StoreProfile.roundingOptions.contains(_cashRounding) ? _cashRounding : 0,
                  decoration: InputDecoration(
                    labelText: hubText(strings, 'sp_cash_rounding'),
                    prefixIcon: const Icon(Icons.money_outlined),
                  ),
                  items: <DropdownMenuItem<double>>[
                    for (final option in StoreProfile.roundingOptions)
                      DropdownMenuItem<double>(
                        value: option,
                        child: Text(_roundingLabel(context, option)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _cashRounding = value);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  value: _weightUnit,
                  decoration: InputDecoration(
                    labelText: hubText(strings, 'sp_weight_unit'),
                    prefixIcon: const Icon(Icons.scale_outlined),
                  ),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(value: 'kg', child: Text('kg')),
                    DropdownMenuItem<String>(value: 'g', child: Text('g')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _weightUnit = value);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: hubText(strings, 'sp_accounting_section'), icon: Icons.account_balance_wallet_outlined),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                DropdownButtonFormField<int>(
                  value: _fiscalMonth < 1 ? 1 : (_fiscalMonth > 12 ? 12 : _fiscalMonth),
                  decoration: InputDecoration(
                    labelText: hubText(strings, 'sp_fiscal_year'),
                    prefixIcon: const Icon(Icons.calendar_month_outlined),
                  ),
                  items: <DropdownMenuItem<int>>[
                    for (var month = 1; month <= 12; month++)
                      DropdownMenuItem<int>(
                        value: month,
                        child: Text(_monthLabel(context, month)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _fiscalMonth = value);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(controller: _salary, label: hubText(strings, 'sp_default_salary'), icon: Icons.payments_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                const SizedBox(height: AppSpacing.md),
                AppTextField(controller: _categories, label: hubText(strings, 'sp_expense_categories'), icon: Icons.category_outlined, maxLines: 2),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppPrimaryButton(
            label: strings.t('save'),
            icon: Icons.save_outlined,
            loading: _saving,
            expanded: true,
            onPressed: _save,
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
