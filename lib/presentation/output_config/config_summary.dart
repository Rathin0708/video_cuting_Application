import 'package:flutter/material.dart';

import '../../domain/models/frame_config.dart';
import '../../domain/models/part_label_config.dart';
import '../../domain/models/split_config.dart';
import '../../domain/models/watermark_config.dart';

class ConfigSummary extends StatelessWidget {
  const ConfigSummary({
    super.key,
    required this.fileName,
    required this.splitConfig,
    required this.watermarkConfig,
    this.frameConfig = const FrameConfig(),
    this.partLabelConfig = const PartLabelConfig(),
  });

  final String? fileName;
  final SplitConfig splitConfig;
  final WatermarkConfig watermarkConfig;
  final FrameConfig frameConfig;
  final PartLabelConfig partLabelConfig;

  @override
  Widget build(BuildContext context) {
    final splitDescription = splitConfig.method == SplitMethod.byDuration
        ? 'Every ${splitConfig.duration?.inSeconds ?? 0}s'
        : '${splitConfig.numberOfParts ?? 0} parts';
    final frameDescription = switch (frameConfig.mode) {
      FrameSizeMode.original => 'Original (no resize)',
      FrameSizeMode.instagramReel => 'Instagram Reel (1080 × 1920)',
      FrameSizeMode.manual => 'Manual (${frameConfig.manualWidth} × ${frameConfig.manualHeight})',
    };
    final watermarkDescription = watermarkConfig.enabled
        ? '${watermarkConfig.type.name} watermark, ${watermarkConfig.position.name}, '
            '${(watermarkConfig.opacity * 100).round()}% opacity'
        : 'Disabled';
    final partLabelDescription = partLabelConfig.enabled ? 'Enabled ("Part - 1", "Part - 2", ...)' : 'Disabled';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row(context, 'File', fileName ?? '—'),
            _row(context, 'Split', splitDescription),
            _row(context, 'Frame Size', frameDescription),
            _row(context, 'Watermark', watermarkDescription),
            _row(context, 'Part Number', partLabelDescription),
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
