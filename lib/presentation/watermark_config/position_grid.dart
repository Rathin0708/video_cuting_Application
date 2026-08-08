import 'package:flutter/material.dart';

import '../../domain/models/watermark_config.dart';

const _gridOrder = [
  WatermarkPosition.topLeft,
  WatermarkPosition.topCenter,
  WatermarkPosition.topRight,
  WatermarkPosition.centerLeft,
  WatermarkPosition.center,
  WatermarkPosition.centerRight,
  WatermarkPosition.bottomLeft,
  WatermarkPosition.bottomCenter,
  WatermarkPosition.bottomRight,
];

/// 3x3 selector matching the 9 watermark position presets
/// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §9 / original PRD §16).
class WatermarkPositionGrid extends StatelessWidget {
  const WatermarkPositionGrid({super.key, required this.selected, required this.onSelected});

  final WatermarkPosition selected;
  final ValueChanged<WatermarkPosition> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 180,
      height: 180,
      child: GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        children: _gridOrder.map((position) {
          final isSelected = position == selected;
          return InkWell(
            onTap: () => onSelected(position),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              decoration: BoxDecoration(
                color: isSelected ? colorScheme.primary : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: isSelected
                  ? Icon(Icons.branding_watermark, size: 16, color: colorScheme.onPrimary)
                  : null,
            ),
          );
        }).toList(),
      ),
    );
  }
}
