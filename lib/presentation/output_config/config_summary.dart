import 'package:flutter/material.dart';

import '../../domain/models/split_config.dart';
import '../../domain/models/watermark_config.dart';

class ConfigSummary extends StatelessWidget {
  const ConfigSummary({
    super.key,
    required this.fileName,
    required this.splitConfig,
    required this.watermarkConfig,
  });

  final String? fileName;
  final SplitConfig splitConfig;
  final WatermarkConfig watermarkConfig;

  @override
  Widget build(BuildContext context) {
    final splitDescription = splitConfig.method == SplitMethod.byDuration
        ? 'Every ${splitConfig.duration?.inSeconds ?? 0}s'
        : '${splitConfig.numberOfParts ?? 0} parts';
    final watermarkDescription = watermarkConfig.enabled
        ? '${watermarkConfig.type.name} watermark, ${watermarkConfig.position.name}, '
            '${(watermarkConfig.opacity * 100).round()}% opacity'
        : 'Disabled';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row(context, 'File', fileName ?? '—'),
            _row(context, 'Split', splitDescription),
            _row(context, 'Watermark', watermarkDescription),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
