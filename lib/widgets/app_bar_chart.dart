import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class ChartBar {
  const ChartBar({required this.label, required this.value});
  final String label;
  final double value;
}

/// رسم بياني شريطي بسيط بدون مكتبات خارجية — يعمل على كل المقاسات.
class AppBarChart extends StatelessWidget {
  const AppBarChart({
    super.key,
    required this.bars,
    this.height = 170,
    this.color,
    this.suffix = '',
  });

  final List<ChartBar> bars;
  final double height;
  final Color? color;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final barColor = color ?? theme.colorScheme.primary;
    var maxValue = 0.0;
    for (final bar in bars) {
      if (bar.value > maxValue) maxValue = bar.value;
    }
    if (maxValue <= 0) maxValue = 1;

    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          for (final bar in bars)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      '${bar.value.toStringAsFixed(0)}$suffix',
                      style: theme.textTheme.labelSmall?.copyWith(color: colors.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: (bar.value / maxValue) * (height - 52),
                      decoration: BoxDecoration(
                        color: barColor.withOpacity(0.85),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      bar.label,
                      style: theme.textTheme.labelSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
