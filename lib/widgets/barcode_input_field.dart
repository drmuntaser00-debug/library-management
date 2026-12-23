import 'package:flutter/material.dart';

/// حقل إدخال باركود/QR في نقطة البيع.
/// يدعم الكتابة اليدوية وقارئات الباركود USB/البلوتوث التي تعمل كلوحة مفاتيح
/// (ترسل الرمز ثم Enter)، فيرسل النص فور الضغط على Enter إلى [onSubmitted].
class BarcodeInputField extends StatefulWidget {
  const BarcodeInputField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onSubmitted,
    this.onCameraTap,
    this.cameraTooltip,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onSubmitted;

  /// زر مسح بالكاميرا (اختياري؛ يظهر فقط إذا مرر).
  final VoidCallback? onCameraTap;
  final String? cameraTooltip;

  @override
  State<BarcodeInputField> createState() => _BarcodeInputFieldState();
}

class _BarcodeInputFieldState extends State<BarcodeInputField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return;
    widget.onSubmitted(value);
    widget.controller.clear();
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      focusNode: _focusNode,
      autofocus: false,
      textInputAction: TextInputAction.done,
      onSubmitted: _submit,
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: const Icon(Icons.qr_code_scanner),
        suffixIcon: widget.onCameraTap == null
            ? IconButton(
                icon: const Icon(Icons.keyboard_return),
                tooltip: widget.cameraTooltip,
                onPressed: () => _submit(widget.controller.text),
              )
            : IconButton(
                icon: const Icon(Icons.photo_camera_outlined),
                tooltip: widget.cameraTooltip,
                onPressed: widget.onCameraTap,
              ),
      ),
    );
  }
}
