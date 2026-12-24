import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../l10n/extras_v5_strings.dart';
import '../models/models.dart';
import '../theme/app_spacing.dart';

/// مربع حوار إدخال الوزن للأصناف التي تُباع بالكيلو/الوزن في نقطة البيع.
class WeightEntryDialog extends StatefulWidget {
  const WeightEntryDialog({super.key, required this.product, this.initialWeight});

  final Product product;
  final double? initialWeight;

  @override
  State<WeightEntryDialog> createState() => _WeightEntryDialogState();
}

class _WeightEntryDialogState extends State<WeightEntryDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialWeight != null ? widget.initialWeight!.toStringAsFixed(3) : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final strings = context.s;
    final raw = _controller.text.trim().replaceAll(',', '.');
    final value = double.tryParse(raw);
    if (value == null || value <= 0) {
      setState(() => _error = v5Text(strings, 'x5_weight_invalid'));
      return;
    }
    Navigator.of(context).pop<double>(value);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return AlertDialog(
      title: Text(v5Text(strings, 'x5_weight_title')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(widget.product.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(
            '${widget.product.unit} • ${widget.product.sellPrice}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: InputDecoration(
              labelText: v5Text(strings, 'x5_weight_hint'),
              errorText: _error,
              suffixText: widget.product.unit,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(strings.t('cancel'))),
        ElevatedButton(onPressed: _submit, child: Text(v5Text(strings, 'x5_weight_add'))),
      ],
    );
  }
}
