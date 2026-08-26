import 'package:equatable/equatable.dart';

/// An auto-incrementing "PartN" text label burned into each split clip —
/// independent of (and combinable with) the main image/text watermark and
/// the frame placement (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md §3.2). The
/// text itself is never stored here: it's always `'Part${clip.index}'`,
/// computed at render time from the existing `ClipSpec.index`
/// (`split_service.dart` already numbers clips 1..N).
class PartLabelConfig extends Equatable {
  const PartLabelConfig({
    this.enabled = false,
    this.xPercent = 0.5,
    this.yPercent = 0.9,
    this.fontSize = 32,
    this.opacity = 0.9,
  });

  final bool enabled;

  /// Position of the label's center, as a fraction of the frame's
  /// width/height (0.0..1.0) — same convention as [FrameConfig]'s offsets.
  final double xPercent;
  final double yPercent;
  final double fontSize;
  final double opacity;

  PartLabelConfig copyWith({
    bool? enabled,
    double? xPercent,
    double? yPercent,
    double? fontSize,
    double? opacity,
  }) {
    return PartLabelConfig(
      enabled: enabled ?? this.enabled,
      xPercent: xPercent ?? this.xPercent,
      yPercent: yPercent ?? this.yPercent,
      fontSize: fontSize ?? this.fontSize,
      opacity: opacity ?? this.opacity,
    );
  }

  @override
  List<Object?> get props => [enabled, xPercent, yPercent, fontSize, opacity];
}
