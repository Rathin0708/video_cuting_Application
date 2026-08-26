import 'package:equatable/equatable.dart';

enum FrameSizeMode { original, instagramReel, manual }

/// How the source video sits inside a target output frame
/// (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md §3.1).
class FrameConfig extends Equatable {
  const FrameConfig({
    this.mode = FrameSizeMode.original,
    this.manualWidth = 1080,
    this.manualHeight = 1920,
    this.offsetXPercent = 0.5,
    this.offsetYPercent = 0.5,
    this.scale = 1.0,
    this.rotationDegrees = 0.0,
  });

  final FrameSizeMode mode;

  /// Only read when [mode] is [FrameSizeMode.manual].
  final int manualWidth;
  final int manualHeight;

  /// Video's center, as a fraction of the frame's width/height (0.0..1.0).
  final double offsetXPercent;
  final double offsetYPercent;

  /// Applied on top of the scale that naturally fits the video inside the
  /// frame — 1.0 is that natural fit; > 1.0 zooms in (may crop past the
  /// frame's edges); < 1.0 zooms out (more letterboxing).
  final double scale;

  /// Free-angle, in degrees (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md §9 —
  /// confirmed not limited to 90° steps).
  final double rotationDegrees;

  /// Null when [mode] is [FrameSizeMode.original] — callers should skip the
  /// frame stage entirely and keep the stream-copy fast path available,
  /// exactly like a disabled watermark today.
  (int, int)? get targetSize => switch (mode) {
        FrameSizeMode.original => null,
        FrameSizeMode.instagramReel => (1080, 1920),
        FrameSizeMode.manual => (manualWidth, manualHeight),
      };

  FrameConfig copyWith({
    FrameSizeMode? mode,
    int? manualWidth,
    int? manualHeight,
    double? offsetXPercent,
    double? offsetYPercent,
    double? scale,
    double? rotationDegrees,
  }) {
    return FrameConfig(
      mode: mode ?? this.mode,
      manualWidth: manualWidth ?? this.manualWidth,
      manualHeight: manualHeight ?? this.manualHeight,
      offsetXPercent: offsetXPercent ?? this.offsetXPercent,
      offsetYPercent: offsetYPercent ?? this.offsetYPercent,
      scale: scale ?? this.scale,
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
    );
  }

  @override
  List<Object?> get props => [
        mode,
        manualWidth,
        manualHeight,
        offsetXPercent,
        offsetYPercent,
        scale,
        rotationDegrees,
      ];
}
