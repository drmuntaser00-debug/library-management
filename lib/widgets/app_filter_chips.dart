import 'package:flutter/material.dart';

class AppFilterOption {
  const AppFilterOption({required this.id, required this.label});
  final String id;
  final String label;
}

/// شريط فلاتر على شكل رقاقات أفقية.
class AppFilterChips extends StatelessWidget {
  const AppFilterChips({
    super.key,
    required this.options,
    required this.selectedId,
    required this.onSelected,
  });

  final List<AppFilterOption> options;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (final option in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(option.label),
                selected: option.id == selectedId,
                onSelected: (_) => onSelected(option.id),
              ),
            ),
        ],
      ),
    );
  }
}
