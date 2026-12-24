import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/l10n/strings_ar.dart';
import 'package:library_management/l10n/strings_en.dart';
import 'package:library_management/services/printing/ble_payload.dart';
import 'package:library_management/services/printing/bluetooth_printer.dart';
import 'package:library_management/services/printing/printer_messages.dart';

void main() {
  group('chunkBlePayload', () {
    test('splits a payload into chunks no larger than the requested size', () {
      final bytes = List<int>.generate(450, (i) => i % 256);
      final chunks = chunkBlePayload(bytes, 180);
      expect(chunks.length, 3);
      expect(chunks[0].length, 180);
      expect(chunks[1].length, 180);
      expect(chunks[2].length, 90);
      expect(chunks.expand((chunk) => chunk).toList(), bytes);
    });

    test('does not add an empty chunk when the payload fits exactly', () {
      final bytes = List<int>.filled(40, 7);
      final chunks = chunkBlePayload(bytes, 20);
      expect(chunks.length, 2);
      expect(chunks.every((chunk) => chunk.length == 20), isTrue);
    });

    test('returns no chunks for an empty payload', () {
      expect(chunkBlePayload(const <int>[], 20), isEmpty);
    });

    test('normalizes out-of-range chunk sizes', () {
      expect(normalizeBleChunkSize(null), bleMinChunkSize);
      expect(normalizeBleChunkSize(4), bleMinChunkSize);
      expect(normalizeBleChunkSize(512), bleMaxChunkSize);
      expect(normalizeBleChunkSize(64), 64);
      // حتى لو طلبنا حجم كبير، التقسيم بيتحد بأقصى حجم آمن.
      final chunks = chunkBlePayload(List<int>.filled(450, 1), 512);
      expect(chunks.length, 3);
      expect(chunks.first.length, bleMaxChunkSize);
    });
  });

  group('parseBluetoothDevices', () {
    test('keeps devices that have an address and ignores the rest', () {
      final devices = parseBluetoothDevices(<dynamic>[
        <String, String>{'name': 'XP-58', 'address': ' 00112233-4455 '},
        <String, String>{'name': 'No Address', 'address': ''},
        'not a map',
        <String, String>{'address': 'AABBCCDD'},
      ]);
      expect(devices.length, 2);
      expect(devices[0].name, 'XP-58');
      expect(devices[0].address, '00112233-4455');
      expect(devices[1].name, '');
      expect(devices[1].address, 'AABBCCDD');
    });

    test('returns an empty list for non-list input', () {
      expect(parseBluetoothDevices(null), isEmpty);
      expect(parseBluetoothDevices('oops'), isEmpty);
    });
  });

  group('printerMessage', () {
    test('returns null when there is no error code', () {
      expect(printerMessage(AppStringsAr, null), isNull);
    });

    test('maps BLE-only codes to localized text', () {
      expect(printerMessage(AppStringsAr, 'BLUETOOTH_OFF'), contains('البلوتوث'));
      expect(printerMessage(AppStringsAr, 'BLUETOOTH_BUSY'), isNotEmpty);
      expect(printerMessage(AppStringsAr, 'BLUETOOTH_PERMISSION'), isNotEmpty);
      expect(printerMessage(AppStringsEn, 'BLUETOOTH_OFF'), contains('Bluetooth'));
      expect(printerMessage(AppStringsEn, 'BLUETOOTH_PERMISSION'), contains('Bluetooth'));
      expect(printerMessage(AppStringsEn, 'BLUETOOTH_BUSY'), isNotEmpty);
    });

    test('falls back to the base dictionary for existing codes', () {
      expect(
        printerMessage(AppStringsEn, 'NO_PRINTER'),
        AppStringsEn.t('printer_no_printer'),
      );
      expect(
        printerMessage(AppStringsEn, 'SOMETHING_UNKNOWN'),
        AppStringsEn.t('printer_connection_failed'),
      );
    });
  });
}
