import 'dart:convert';

import '../../models/models.dart';

/// قنوات التكامل التي تحتاج إنترنت أو حساب تجاري — مجهزة كخطافات فقط
/// (بناء الحمولة والتحقق) وتعمل بالتقسيط عند تفعيلها من الإعدادات.
enum IntegrationChannel { whatsapp, eInvoice, instapay, meeza }

const Map<String, String> integrationSettingKeys = <String, String>{
  'whatsapp': 'integration_whatsapp_enabled',
  'einvoice': 'integration_einvoice_enabled',
  'instapay': 'integration_instapay_enabled',
  'meeza': 'integration_meeza_enabled',
};

const Map<IntegrationChannel, String> integrationChannelKeys = <IntegrationChannel, String>{
  IntegrationChannel.whatsapp: 'whatsapp',
  IntegrationChannel.eInvoice: 'einvoice',
  IntegrationChannel.instapay: 'instapay',
  IntegrationChannel.meeza: 'meeza',
};

const Map<IntegrationChannel, String> integrationPlaceholderAr = <IntegrationChannel, String>{
  IntegrationChannel.whatsapp: 'واتساب بزنس: يُحفظ رقم العميل والرسالة، والإرسال يتفعل بعد ربط الإنترنت وحساب WhatsApp Business.',
  IntegrationChannel.eInvoice: 'الفاتورة الإلكترونية المصرية: تُبنى البيانات ويُرسل الـUUID/الختم عند تفعيل التكامل مع مصلحة الضرائب.',
  IntegrationChannel.instapay: 'إنستا باي: يُنشأ رابط دفع مدفوعات عند تفعيل حساب التاجر.',
  IntegrationChannel.meeza: 'ميزة: يُنشأ طلب دفع عند تفعيل حساب التاجر.',
};

class IntegrationFlags {
  const IntegrationFlags({
    this.whatsapp = false,
    this.eInvoice = false,
    this.instapay = false,
    this.meeza = false,
  });

  final bool whatsapp;
  final bool eInvoice;
  final bool instapay;
  final bool meeza;

  bool isEnabled(IntegrationChannel channel) {
    switch (channel) {
      case IntegrationChannel.whatsapp:
        return whatsapp;
      case IntegrationChannel.eInvoice:
        return eInvoice;
      case IntegrationChannel.instapay:
        return instapay;
      case IntegrationChannel.meeza:
        return meeza;
    }
  }

  factory IntegrationFlags.fromSettings(Map<String, String> settings) => IntegrationFlags(
        whatsapp: settings[integrationSettingKeys['whatsapp']] == '1',
        eInvoice: settings[integrationSettingKeys['einvoice']] == '1',
        instapay: settings[integrationSettingKeys['instapay']] == '1',
        meeza: settings[integrationSettingKeys['meeza']] == '1',
      );
}

/// رسالة واتساب جاهزة (نص فقط، بلا إرسال).
class WhatsAppInvoiceMessage {
  const WhatsAppInvoiceMessage({
    required this.phone,
    required this.invoiceNumber,
    required this.total,
    required this.customerName,
  });

  final String phone;
  final String invoiceNumber;
  final double total;
  final String customerName;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'messaging_product': 'whatsapp',
        'to': phone.replaceAll(RegExp(r'[^0-9+]'), ''),
        'type': 'template',
        'template': <String, dynamic>{
          'name': 'invoice_ready',
          'language': <String, String>{'code': 'ar'},
          'components': <Map<String, dynamic>>[
            <String, dynamic>{
              'type': 'body',
              'parameters': <Map<String, String>>[
                <String, String>{'type': 'text', 'text': customerName},
                <String, String>{'type': 'text', 'text': invoiceNumber},
                <String, String>{'type': 'text', 'text': total.toStringAsFixed(2)},
              ],
            },
          ],
        },
      };
}

/// مسودة فاتورة إلكترونية مصرية مبسطة (بنية ETA المبسطة).
class EInvoiceDraft {
  const EInvoiceDraft({
    required this.issuerName,
    required this.issuerTaxNumber,
    required this.invoiceNumber,
    required this.dateTime,
    required this.lines,
    required this.total,
  });

  final String issuerName;
  final String issuerTaxNumber;
  final String invoiceNumber;
  final DateTime dateTime;
  final List<SaleItem> lines;
  final double total;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'issuer': <String, dynamic>{
          'name': issuerName,
          'type': 'B',
          'registrationNumber': issuerTaxNumber,
        },
        'receiver': <String, dynamic>{'name': 'final consumer', 'type': 'P'},
        'documentType': 'I',
        'documentTypeVersion': '1.0',
        'internalID': invoiceNumber,
        'dateTimeIssued': dateTime.toUtc().toIso8601String(),
        'totalAmount': total,
        'taxTotals': <Map<String, dynamic>>[
          <String, dynamic>{'taxType': 'T1', 'amount': 0},
        ],
        'invoiceLines': <Map<String, dynamic>>[
          for (var i = 0; i < lines.length; i++)
            <String, dynamic>{
              'internalCode': lines[i].productId?.toString() ?? 'L$i',
              'description': lines[i].productName,
              'itemType': 'GS1',
              'quantity': lines[i].quantity,
              'unitType': 'EA',
              'unitValue': <String, dynamic>{
                'currencySold': 'EGP',
                'amountEGP': lines[i].unitPrice,
              },
              'salesTotal': lines[i].total,
              'total': lines[i].total,
            },
        ],
      };

  String toJsonString() => jsonEncode(toJson());
}

/// رابط دفع (إنستا باي/ميزة) للطلب — يُستخدم بعد تفعيل الحساب فقط.
class PaymentLinkDraft {
  const PaymentLinkDraft({
    required this.channel,
    required this.invoiceNumber,
    required this.amount,
  });

  final IntegrationChannel channel;
  final String invoiceNumber;
  final double amount;

  String toQueryString() => <String>[
        'channel=${integrationChannelKeys[channel]}',
        'reference=${Uri.encodeComponent(invoiceNumber)}',
        'amount=${amount.toStringAsFixed(2)}',
        'currency=EGP',
      ].join('&');
}

/// يبني الحمولة فقط عند تفعيل القناة؛ وإلا يعيد null (لا إرسال ولا وهم بالعمل).
String? buildWhatsAppPayload({
  required IntegrationFlags flags,
  required WhatsAppInvoiceMessage message,
}) =>
    flags.whatsapp ? jsonEncode(message.toJson()) : null;

String? buildEInvoicePayload({
  required IntegrationFlags flags,
  required EInvoiceDraft draft,
}) =>
    flags.eInvoice ? draft.toJsonString() : null;

String? buildPaymentLink({
  required IntegrationFlags flags,
  required PaymentLinkDraft draft,
}) =>
    flags.isEnabled(draft.channel) ? 'https://pay.local/r?${draft.toQueryString()}' : null;
