import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

import '../services/accounting/ledger.dart';

/// نصوص وحدة الحسابات (عربي/إنجليزي).
const Map<String, Map<String, String>> _accountingStrings = <String, Map<String, String>>{
  'ar': <String, String>{
    'accounting_title': 'الحسابات',
    'accounting_forbidden': 'شاشة الحسابات للمالك أو المحاسب فقط',
    'accounting_tab_expenses': 'المصروفات',
    'accounting_tab_salaries': 'المرتبات',
    'accounting_tab_capital': 'رأس المال',
    'accounting_tab_pl': 'الأرباح',
    'accounting_tab_cash': 'النقدية',
    'acc_month': 'الشهر',
    'acc_total': 'الإجمالي',
    'acc_add': 'إضافة',
    'acc_cancel': 'إلغاء',
    'acc_save': 'حفظ',
    'acc_delete': 'حذف',
    'acc_empty': 'لا يوجد بيانات',
    'acc_loading': 'جارٍ التحميل',
    'acc_error': 'حصل خطأ',
    'acc_saved': 'تم الحفظ',
    'acc_confirm_delete': 'تأكيد الحذف؟',
    'acc_yes': 'نعم',
    'acc_no': 'لا',
    'cat_electricity': 'كهرباء',
    'cat_water': 'مياه',
    'cat_rent': 'إيجار',
    'cat_internet': 'إنترنت',
    'cat_salaries': 'رواتب',
    'cat_supplies': 'مستلزمات',
    'cat_maintenance': 'صيانة',
    'cat_marketing': 'تسويق',
    'cat_other': 'أخرى',
    'st_paid': 'مدفوع',
    'st_pending': 'معلق',
    'st_approved': 'معتمد',
    'st_rejected': 'مرفوض',
    'sal_unpaid': 'لم تصرف',
    'sal_pending_approval': 'مستني اعتماد المالية',
    'sal_approved': 'صُرفت',
    'sal_rejected': 'مرفوض',
    'exp_new': 'مصروف جديد',
    'exp_category': 'البند',
    'exp_amount': 'المبلغ',
    'exp_date': 'التاريخ',
    'exp_note': 'ملاحظة',
    'exp_status': 'الحالة',
    'exp_approve': 'اعتماد',
    'exp_reject': 'رفض',
    'exp_invalid_amount': 'اكتب مبلغ صحيح',
    'sal_paid_this_month': 'صُرفت هذا الشهر',
    'sal_request_finance': 'تروح للمالية',
    'sal_approve': 'اعتماد',
    'sal_reject': 'رفض',
    'sal_no_employees': 'لا يوجد موظفون مسجلون',
    'sal_total_paid': 'إجمالي المرتبات المصروفة',
    'cap_opening': 'رأس المال الافتتاحي',
    'cap_injections': 'ضخ زيادة',
    'cap_withdrawals': 'مسحوبات المالك',
    'cap_inventory': 'قيمة المخزون بالتكلفة',
    'cap_total': 'إجمالي رأس المال',
    'cap_equity': 'حق الملكية',
    'cap_add': 'حركة رأس مال جديدة',
    'cap_type': 'النوع',
    'cap_opening_type': 'افتتاحي',
    'cap_injection': 'ضخ رأس مال',
    'cap_withdrawal': 'مسحوبات',
    'pl_revenue': 'الإيراد',
    'pl_cogs': 'تكلفة البضاعة المباعة',
    'pl_gross': 'الربح الإجمالي',
    'pl_opex': 'المصروفات التشغيلية',
    'pl_net': 'صافي الربح',
    'pl_gross_margin': 'هامش الربح الإجمالي %',
    'pl_net_margin': 'هامش صافي الربح %',
    'pl_monthly': 'آخر 6 شهور',
    'pl_profitable': 'ربح',
    'pl_loss': 'خسارة',
    'cf_inflow': 'الداخل',
    'cf_outflow': 'الخارج',
    'cf_net': 'الصافي',
    'cf_sales_collected': 'مبيعات محصلة',
    'cf_capital_in': 'رأس مال داخل',
    'cf_expenses_out': 'مصروفات مدفوعة',
    'cf_withdrawals_out': 'مسحوبات المالك',
  },
  'en': <String, String>{
    'accounting_title': 'Accounting',
    'accounting_forbidden': 'Accounting is for the owner or accountant only',
    'accounting_tab_expenses': 'Expenses',
    'accounting_tab_salaries': 'Salaries',
    'accounting_tab_capital': 'Capital',
    'accounting_tab_pl': 'P&L',
    'accounting_tab_cash': 'Cash',
    'acc_month': 'Month',
    'acc_total': 'Total',
    'acc_add': 'Add',
    'acc_cancel': 'Cancel',
    'acc_save': 'Save',
    'acc_delete': 'Delete',
    'acc_empty': 'No data',
    'acc_loading': 'Loading',
    'acc_error': 'Something went wrong',
    'acc_saved': 'Saved',
    'acc_confirm_delete': 'Delete this?',
    'acc_yes': 'Yes',
    'acc_no': 'No',
    'cat_electricity': 'Electricity',
    'cat_water': 'Water',
    'cat_rent': 'Rent',
    'cat_internet': 'Internet',
    'cat_salaries': 'Salaries',
    'cat_supplies': 'Supplies',
    'cat_maintenance': 'Maintenance',
    'cat_marketing': 'Marketing',
    'cat_other': 'Other',
    'st_paid': 'Paid',
    'st_pending': 'Pending',
    'st_approved': 'Approved',
    'st_rejected': 'Rejected',
    'sal_unpaid': 'Not paid',
    'sal_pending_approval': 'Waiting finance approval',
    'sal_approved': 'Paid',
    'sal_rejected': 'Rejected',
    'exp_new': 'New expense',
    'exp_category': 'Category',
    'exp_amount': 'Amount',
    'exp_date': 'Date',
    'exp_note': 'Note',
    'exp_status': 'Status',
    'exp_approve': 'Approve',
    'exp_reject': 'Reject',
    'exp_invalid_amount': 'Enter a valid amount',
    'sal_paid_this_month': 'Paid this month',
    'sal_request_finance': 'Send to finance',
    'sal_approve': 'Approve',
    'sal_reject': 'Reject',
    'sal_no_employees': 'No employees yet',
    'sal_total_paid': 'Total paid salaries',
    'cap_opening': 'Opening capital',
    'cap_injections': 'Injections',
    'cap_withdrawals': 'Owner withdrawals',
    'cap_inventory': 'Inventory at cost',
    'cap_total': 'Total capital',
    'cap_equity': 'Owner equity',
    'cap_add': 'New capital movement',
    'cap_type': 'Type',
    'cap_opening_type': 'Opening',
    'cap_injection': 'Capital injection',
    'cap_withdrawal': 'Withdrawal',
    'pl_revenue': 'Revenue',
    'pl_cogs': 'Cost of goods sold',
    'pl_gross': 'Gross profit',
    'pl_opex': 'Operating expenses',
    'pl_net': 'Net profit',
    'pl_gross_margin': 'Gross margin %',
    'pl_net_margin': 'Net margin %',
    'pl_monthly': 'Last 6 months',
    'pl_profitable': 'Profit',
    'pl_loss': 'Loss',
    'cf_inflow': 'Inflow',
    'cf_outflow': 'Outflow',
    'cf_net': 'Net',
    'cf_sales_collected': 'Sales collected',
    'cf_capital_in': 'Capital in',
    'cf_expenses_out': 'Expenses paid',
    'cf_withdrawals_out': 'Owner withdrawals',
  },
};

/// يختار النص حسب لغة التطبيق الحالية.
String accountingText(BuildContext context, String key) {
  final code = Localizations.maybeLocaleOf(context)?.languageCode ??
      PlatformDispatcher.instance.locale.languageCode;
  final table = _accountingStrings[code == 'en' ? 'en' : 'ar']!;
  return table[key] ?? _accountingStrings['ar']![key] ?? key;
}

String expenseCategoryLabel(BuildContext context, ExpenseCategory category) {
  switch (category) {
    case ExpenseCategory.electricity:
      return accountingText(context, 'cat_electricity');
    case ExpenseCategory.water:
      return accountingText(context, 'cat_water');
    case ExpenseCategory.rent:
      return accountingText(context, 'cat_rent');
    case ExpenseCategory.internet:
      return accountingText(context, 'cat_internet');
    case ExpenseCategory.salaries:
      return accountingText(context, 'cat_salaries');
    case ExpenseCategory.supplies:
      return accountingText(context, 'cat_supplies');
    case ExpenseCategory.maintenance:
      return accountingText(context, 'cat_maintenance');
    case ExpenseCategory.marketing:
      return accountingText(context, 'cat_marketing');
    case ExpenseCategory.other:
      return accountingText(context, 'cat_other');
  }
}

String expenseStatusLabel(BuildContext context, ExpenseStatus status) {
  switch (status) {
    case ExpenseStatus.paid:
      return accountingText(context, 'st_paid');
    case ExpenseStatus.pending:
      return accountingText(context, 'st_pending');
    case ExpenseStatus.approved:
      return accountingText(context, 'st_approved');
    case ExpenseStatus.rejected:
      return accountingText(context, 'st_rejected');
  }
}

String salaryStatusLabel(BuildContext context, SalaryStatus status) {
  switch (status) {
    case SalaryStatus.unpaid:
      return accountingText(context, 'sal_unpaid');
    case SalaryStatus.pendingApproval:
      return accountingText(context, 'sal_pending_approval');
    case SalaryStatus.approved:
      return accountingText(context, 'sal_approved');
    case SalaryStatus.rejected:
      return accountingText(context, 'sal_rejected');
  }
}

String capitalTypeLabel(BuildContext context, String type) {
  switch (type) {
    case 'opening':
      return accountingText(context, 'cap_opening_type');
    case 'withdrawal':
      return accountingText(context, 'cap_withdrawal');
    default:
      return accountingText(context, 'cap_injection');
  }
}
