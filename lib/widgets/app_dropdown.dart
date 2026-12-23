import 'package:flutter/material.dart';

/// قائمة منسدلة موحدة.
class AppDropdownField<T> extends StatelessWidget {
  const AppDropdownField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.label,
    this.icon,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final hasValue = items.any((item) => item.value == value);
    return DropdownButtonFormField<T>(
      value: hasValue ? value : null,
      isExpanded: true,
      items: items,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: icon == null ? null : Icon(icon),
      ),
    );
  }
}
