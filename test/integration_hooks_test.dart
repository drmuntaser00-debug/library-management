import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/integrations/accounting_export.dart';
import 'package:library_management/services/integrations/delivery_hooks.dart';
import 'package:library_management/services/integrations/integration_hooks.dart';

Sale _sale({double total = 114, double paid = 100, double tax = 14}) => Sale(
      id: 1,
      invoiceNumber: 'INV-1',
      customerName: 'أحمد',
      subtotal: 100,
      taxAmount: tax,
      totalAmount: total,
      paidAmount: paid,
      remainingAmount: total - paid,
      saleDate: DateTime(2026, 6, 1),
      createdAt: DateTime(2026, 6, 1),
      updatedAt: DateTime(2026, 6, 1),
    );

void main() {
  group('integration flags', () {
    const flags = IntegrationFlags();

    test('everything is off by default so nothing pretends to be live', () {
      for (final channel in IntegrationChannel.values) {
        expect(flags.isEnabled(channel), isFalse);
      }
      expect(buildWhatsAppPayload(flags: flags, message: const WhatsAppInvoiceMessage(phone: '201000000000', invoiceNumber: 'INV-1', total: 10, customerName: 'أحمد')), isNull);
      expect(buildPaymentLink(flags: flags, draft: const PaymentLinkDraft(channel: IntegrationChannel.instapay, invoiceNumber: 'INV-1', amount: 10)), isNull);
    });

    test('setting keys round-trip through flags', () {
      final parsed = IntegrationFlags.fromSettings(<String, String>{
        integrationSettingKeys['whatsapp']!: '1',
        integrationSettingKeys['einvoice']!: '0',
        integrationSettingKeys['instapay']!: '1',
        integrationSettingKeys['meeza']!: '0',
      });
      expect(parsed.whatsapp, isTrue);
      expect(parsed.eInvoice, isFalse);
      expect(parsed.instapay, isTrue);
      expect(parsed.meeza, isFalse);
    });

    test('whatsapp payload only exists when enabled and is Arabic template shaped', () {
      final enabled = const IntegrationFlags(whatsapp: true);
      final payload = buildWhatsAppPayload(
        flags: enabled,
        message: const WhatsAppInvoiceMessage(
          phone: '+20 100 000 0000',
          invoiceNumber: 'INV-9',
          total: 250.5,
          customerName: 'منى',
        ),
      );
      expect(payload, isNotNull);
      final decoded = jsonDecode(payload!) as Map<String, dynamic>;
      expect(decoded['to'], '201000000000');
      final template = decoded['template'] as Map<String, dynamic>;
      expect((template['language'] as Map<String, dynamic>)['code'], 'ar');
    });

    test('e-invoice draft carries the ETA structure with lines', () {
      final draft = EInvoiceDraft(
        issuerName: 'متجر',
        issuerTaxNumber: '123456789',
        invoiceNumber: 'INV-1',
        dateTime: DateTime(2026, 6, 1),
        lines: <SaleItem>[
          SaleItem(
            saleId: 1,
            productId: 5,
            productName: 'شاي',
            quantity: 2,
            unitPrice: 10,
            total: 20,
            createdAt: DateTime(2026, 6, 1),
          ),
        ],
        total: 20,
      );
      final enabled = const IntegrationFlags(eInvoice: true);
      final payload = buildEInvoicePayload(flags: enabled, draft: draft);
      final decoded = jsonDecode(payload!) as Map<String, dynamic>;
      expect(decoded['documentType'], 'I');
      expect((decoded['issuer'] as Map<String, dynamic>)['registrationNumber'], '123456789');
      expect((decoded['invoiceLines'] as List<dynamic>).length, 1);
    });
  });

  group('delivery hooks', () {
    test('external order resolves only mapped products', () {
      const order = ExternalOrder(
        platform: DeliveryPlatform.talabat,
        reference: 'T-55',
        customerName: 'عميل',
        customerPhone: '201000000000',
        lines: <ExternalOrderLine>[
          ExternalOrderLine(platformItemId: 'A1', quantity: 2, name: 'برجر'),
          ExternalOrderLine(platformItemId: 'ZZ', quantity: 1, name: 'غير معروف'),
        ],
      );
      final resolved = order.resolve(const <DeliveryItemMapping>[
        DeliveryItemMapping(platformItemId: 'A1', productId: 7),
      ]);
      expect(resolved.length, 1);
      expect(resolved.first.productId, 7);
      expect(resolved.first.quantity, 2);
      expect(externalOrderLabel(order), contains('talabat'));
    });

    test('status payload is gated behind flags', () {
      expect(
        buildDeliveryStatusPayload(
          flags: const IntegrationFlags(),
          platform: DeliveryPlatform.talabat,
          reference: 'T-1',
          status: 'ready',
        ),
        isNull,
      );
      final payload = buildDeliveryStatusPayload(
        flags: const IntegrationFlags(whatsapp: true),
        platform: DeliveryPlatform.talabat,
        reference: 'T-1',
        status: 'ready',
      );
      expect(jsonDecode(payload!)['status'], 'ready');
    });
  });

  group('accounting export', () {
    test('sales csv carries header, invoice row and item rows', () {
      final csv = AccountingExport.salesCsv(
        <Sale>[_sale()],
        <SaleItem>[
          SaleItem(
            saleId: 1,
            productId: 3,
            productName: 'قهوة, سادة',
            quantity: 2,
            unitPrice: 50,
            total: 100,
            createdAt: DateTime(2026, 6, 1),
          ),
        ],
      );
      expect(csv.contains('invoice,customer,date'), isTrue);
      expect(csv.contains('INV-1'), isTrue);
      expect(csv.contains('"قهوة, سادة"'), isTrue);
    });

    test('journal keeps debits equal to credits per invoice', () {
      final csv = AccountingExport.journalCsv(<Sale>[_sale()]);
      var debit = 0.0;
      var credit = 0.0;
      for (final line in csv.trim().split('\n').skip(1)) {
        final parts = line.split(',');
        debit += double.parse(parts[3]);
        credit += double.parse(parts[4]);
      }
      expect(debit, closeTo(credit, 0.001));
      expect(debit, closeTo(114, 0.001));
    });

    test('api payload is valid json with one invoice', () {
      final decoded = jsonDecode(AccountingExport.apiPayload(<Sale>[_sale()])) as Map<String, dynamic>;
      expect(decoded['currency'], 'EGP');
      expect((decoded['invoices'] as List<dynamic>).length, 1);
    });
  });
}
