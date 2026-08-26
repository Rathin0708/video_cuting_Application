import '../../core/frame_placement_math.dart';
import '../../domain/models/frame_config.dart';

class FrameFilterPlan {
  const FrameFilterPlan({required this.filter});

  /// A comma-chainable filter fragment (`rotate=...,scale=...,pad=...,crop=...`)
  /// that composes the source video into the target frame. Meant to be
  /// prepended to whatever the main watermark stage contributes.
  final String filter;
}

/// Builds the FFmpeg `rotate`/`scale`/`pad`/`crop` chain that composes a
/// source video into a target output frame
/// (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md §4). Pure string-building — no
/// process execution — mirrors [WatermarkFilterBuilder]'s shape so every
/// frame-size/scale/rotation/offset combination is unit-testable without
/// FFmpeg installed.
class FrameFilterBuilder {
  const FrameFilterBuilder();

  /// Returns null when [config.mode] is [FrameSizeMode.original] — callers
  /// should skip this stage entirely (frame customization is off, the
  /// stream-copy fast path stays available).
  FrameFilterPlan? build(
    FrameConfig config, {
    required int sourceWidth,
    required int sourceHeight,
  }) {
    final target = config.targetSize;
    if (target == null) return null;
    final (frameWidth, frameHeight) = target;

    final placement = FramePlacementMath.compute(
      sourceWidth: sourceWidth,
      sourceHeight: sourceHeight,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      scale: config.scale,
      rotationDegrees: config.rotationDegrees,
      offsetXPercent: config.offsetXPercent,
      offsetYPercent: config.offsetYPercent,
    );

    final segments = <String>[
      if (config.rotationDegrees != 0)
        'rotate=${_radians(config.rotationDegrees)}:ow=${placement.rotatedWidth}:oh=${placement.rotatedHeight}:c=black',
      'scale=${placement.renderedWidth}:${placement.renderedHeight}',
      'pad=${placement.padWidth}:${placement.padHeight}:${placement.padX}:${placement.padY}:color=black',
      'crop=$frameWidth:$frameHeight:${placement.cropX}:${placement.cropY}',
    ];

    return FrameFilterPlan(filter: segments.join(','));
  }

  String _radians(double degrees) => (degrees * 3.141592653589793 / 180).toStringAsFixed(6);
}
