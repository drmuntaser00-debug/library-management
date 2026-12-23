/// أدوات خالصة (بدون Flutter) لتجهيز حمولة ESC/POS لطابعات البلوتوث BLE على آيفون.
///
/// طابعة BLE بتستقبل البيانات على شكل حزم صغيرة؛ حجم الحزمة بيتحدد من الـ MTU
/// اللي بيقولها النظام، وبنقسّم الرسالة الطويلة عليه مع مهلة قصيرة بين كل حزمة
/// حتى مخزن الطابعة ما يفيضش.

/// أصغر حجم حزمة نستخدمه (الحد الآمن الافتراضي في BLE: 20 بايت).
const int bleMinChunkSize = 20;

/// أكبر حجم حزمة نسمح بيه مهما كانت الـ MTU (بعض الطابعات بترفض الحزم الكبيرة).
const int bleMaxChunkSize = 200;

/// المهلة بين كل حزمة والتانية.
const Duration bleChunkDelay = Duration(milliseconds: 20);

/// مهلة بعد آخر حزمة وقبل قفل الاتصال (حتى الطابعة تخلّص آخر حزمة).
const Duration bleSettleDelay = Duration(milliseconds: 250);

/// يضبط حجم الحزمة الراجع من النظام داخل المدى الآمن.
int normalizeBleChunkSize(int? value) {
  if (value == null || value < bleMinChunkSize) return bleMinChunkSize;
  if (value > bleMaxChunkSize) return bleMaxChunkSize;
  return value;
}

/// يقسّم [bytes] إلى حزم بحجم لا يتجاوز [chunkSize] (بعد ضبطه داخل المدى).
List<List<int>> chunkBlePayload(List<int> bytes, int chunkSize) {
  final size = normalizeBleChunkSize(chunkSize);
  if (bytes.isEmpty) return const <List<int>>[];
  final chunks = <List<int>>[];
  for (var start = 0; start < bytes.length; start += size) {
    final end = start + size < bytes.length ? start + size : bytes.length;
    chunks.add(bytes.sublist(start, end));
  }
  return chunks;
}
