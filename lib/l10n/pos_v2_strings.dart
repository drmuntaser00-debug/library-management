import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص نقطة البيع الحديثة (الدفع النقدي، خصم البند، المخزون، ملخص اليوم).
/// محفوظة في ملف مستقل حتى لا تضخم قواميس التطبيق الأساسية.
const Map<String, String> _posV2Ar = <String, String>{
  // ملخص اليوم
  'daily_summary_title': 'ملخص اليوم',
  'daily_summary_open': 'ملخص اليوم',
  'today': 'اليوم',
  'kpi_takings': 'المحصّل',
  'kpi_net_sales': 'صافي المبيعات',
  'kpi_transactions': 'عدد الفواتير',
  'kpi_average_sale': 'متوسط الفاتورة',
  'takings_by_hour': 'المبيعات حسب الساعة',
  'hour_chart_empty': 'لا توجد مبيعات لعرضها',
  'cash_vs_card': 'طرق الدفع',
  'expected_cash_drawer': 'النقدية المتوقعة في الدرج',
  'debt_collected_cash': 'نقد محصّل من الديون',
  'top_products_title': 'الأكثر مبيعاً',
  'top_products_empty': 'لا مبيعات في هذا اليوم',
  'recent_transactions': 'أحدث الفواتير',
  'no_sales_day': 'لا توجد فواتير في هذا اليوم',
  'reprint': 'إعادة طباعة',
  'sales_tax_collected': 'ضريبة محصّلة',
  'total_discounts': 'إجمالي الخصومات',
  // الدفع النقدي
  'cash_sheet_title': 'الدفع النقدي',
  'cash_amount_due': 'المبلغ المطلوب',
  'cash_tendered': 'المدفوع',
  'cash_change': 'الباقي',
  'cash_insufficient': 'المبلغ أقل من الإجمالي',
  'cash_confirm_pay': 'تأكيد الدفع',
  'cash_clear': 'مسح',
  'quick_amounts': 'مبالغ سريعة',
  // خصم البند والإعفاء الضريبي
  'line_discount': 'خصم البند',
  'line_discount_percent': 'نسبة %',
  'line_discount_amount': 'مبلغ',
  'line_discount_apply': 'تطبيق',
  'line_discount_clear': 'إزالة الخصم',
  'line_discount_hint': 'النسبة تُحسب على إجمالي البند ثم يُطرح المبلغ، والخصم لا يتجاوز قيمة البند',
  'tax_exempt_badge': 'معفى',
  'tax_exempt_field': 'معفى من الضريبة',
  'shelf_code_field': 'كود الرف (اختياري)',
  'shelf_code_short': 'رف',
  'receipt_barcode_hint': 'امسح الباركود للرجوع للفاتورة',
  'product_tile_stock': 'المتاح {qty}',
  // المخزون
  'inventory_value_cost': 'قيمة المخزون بالتكلفة',
  'inventory_low_count': 'نواقص',
  'inventory_out_count': 'نفد المخزون',
  'inventory_all': 'الكل',
  'inventory_products_title': 'الأصناف (حسب الاستعجال)',
  'stock_adjust_title': 'تعديل المخزون',
  'stock_receive': 'استلام',
  'stock_remove': 'صرف',
  'stock_recount': 'جرد',
  'stock_current': 'الرصيد الحالي: {qty}',
  'stock_receive_qty': 'الكمية المستلمة',
  'stock_remove_qty': 'الكمية المصروفة',
  'stock_recount_qty': 'الكمية الفعلية المعدودة',
  'stock_note': 'ملاحظة (اختياري)',
  'stock_saved': 'تم تعديل المخزون',
  'stock_new_balance': 'الرصيد بعد التعديل: {qty}',
  'movement_history_title': 'حركة الصنف',
  'movement_history_empty': 'لا توجد حركات مسجلة',
  'stock_history_open': 'السجل',
};

const Map<String, String> _posV2En = <String, String>{
  'daily_summary_title': 'Daily Summary',
  'daily_summary_open': 'Daily summary',
  'today': 'Today',
  'kpi_takings': 'Takings',
  'kpi_net_sales': 'Net sales',
  'kpi_transactions': 'Transactions',
  'kpi_average_sale': 'Avg. sale',
  'takings_by_hour': 'Sales by hour',
  'hour_chart_empty': 'No sales to chart',
  'cash_vs_card': 'Payment methods',
  'expected_cash_drawer': 'Expected cash in drawer',
  'debt_collected_cash': 'Debt collected (cash)',
  'top_products_title': 'Top products',
  'top_products_empty': 'No sales on this day',
  'recent_transactions': 'Recent transactions',
  'no_sales_day': 'No sales on this day',
  'reprint': 'Reprint',
  'sales_tax_collected': 'Tax collected',
  'total_discounts': 'Total discounts',
  'cash_sheet_title': 'Cash payment',
  'cash_amount_due': 'Amount due',
  'cash_tendered': 'Tendered',
  'cash_change': 'Change',
  'cash_insufficient': 'Amount is less than the total',
  'cash_confirm_pay': 'Confirm payment',
  'cash_clear': 'Clear',
  'quick_amounts': 'Quick amounts',
  'line_discount': 'Line discount',
  'line_discount_percent': 'Percent %',
  'line_discount_amount': 'Amount',
  'line_discount_apply': 'Apply',
  'line_discount_clear': 'Remove discount',
  'line_discount_hint': 'Percent is taken on the line total then the amount is subtracted; the discount never exceeds the line',
  'tax_exempt_badge': 'Tax-free',
  'tax_exempt_field': 'Tax-exempt product',
  'shelf_code_field': 'Shelf code (optional)',
  'shelf_code_short': 'Shelf',
  'receipt_barcode_hint': 'Scan the barcode to find the invoice',
  'product_tile_stock': '{qty} left',
  'inventory_value_cost': 'Stock value at cost',
  'inventory_low_count': 'Low stock',
  'inventory_out_count': 'Out of stock',
  'inventory_all': 'All',
  'inventory_products_title': 'Products (by urgency)',
  'stock_adjust_title': 'Adjust stock',
  'stock_receive': 'Receive',
  'stock_remove': 'Remove',
  'stock_recount': 'Recount',
  'stock_current': 'Current stock: {qty}',
  'stock_receive_qty': 'Quantity received',
  'stock_remove_qty': 'Quantity removed',
  'stock_recount_qty': 'Counted quantity',
  'stock_note': 'Note (optional)',
  'stock_saved': 'Stock updated',
  'stock_new_balance': 'New balance: {qty}',
  'movement_history_title': 'Movement history',
  'movement_history_empty': 'No movements recorded',
  'stock_history_open': 'History',
};

/// يرجع النص المناسب للغة الحالية؛ لو المفتاح مش موجود هنا يرجع لقاموس التطبيق.
String posV2Text(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _posV2En : _posV2Ar;
  return map[key] ?? strings.t(key);
}

/// نص مع استبدال المتغيرات {name}.
String posV2Format(AppStrings strings, String key, Map<String, Object> args) {
  var text = posV2Text(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
