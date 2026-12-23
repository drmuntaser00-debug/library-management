import '../../l10n/app_strings.dart';
import '../../l10n/printer_ble_strings.dart';

/// ترجمة أكواد نتائج الطباعة إلى نصوص للمستخدم.
String? printerMessage(AppStrings strings, String? code) {
  if (code == null) return null;
  switch (code) {
    case 'NO_PRINTER':
      return strings.t('printer_no_printer');
    case 'TIMEOUT':
      return strings.t('printer_timeout');
    case 'CONNECTION_FAILED':
      return strings.t('printer_connection_failed');
    case 'BLUETOOTH_UNSUPPORTED':
      return printerBleText(strings, 'printer_bluetooth_unsupported');
    case 'BLUETOOTH_OFF':
      return printerBleText(strings, 'printer_bluetooth_off');
    case 'BLUETOOTH_NOT_CONNECTED':
      return strings.t('printer_bluetooth_not_connected');
    case 'BLUETOOTH_PERMISSION':
      return printerBleText(strings, 'printer_bluetooth_permission');
    case 'BLUETOOTH_BUSY':
      return printerBleText(strings, 'printer_bluetooth_busy');
    case 'BLUETOOTH_FAILED':
      return strings.t('printer_bluetooth_failed');
    case 'PRINT_FAILED':
    case 'SYSTEM_TRANSPORT_NEEDS_PDF':
      return strings.t('printer_system_failed');
    default:
      return strings.t('printer_connection_failed');
  }
}
