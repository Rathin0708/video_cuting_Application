import 'dart:math' as math;

/// Geometry for placing a source video inside a target output frame —
/// shared by [FrameFilterBuilder] (which turns it into FFmpeg filter
/// arguments) and, in a later phase, the visual canvas editor, so what the
/// user sees on screen can never drift from what FFmpeg actually renders
/// (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md §4.2).
class FramePlacement {
  const FramePlacement({
    required this.rotatedWidth,
    required this.rotatedHeight,
    required this.renderedScale,
    required this.renderedWidth,
    required this.renderedHeight,
    required this.padWidth,
    required this.padHeight,
    required this.padX,
    required this.padY,
    required this.cropX,
    required this.cropY,
  });

  /// The source's own bounding box after rotation, before any frame-fit scaling.
  final int rotatedWidth;
  final int rotatedHeight;

  /// The uniform scale factor applied to the (rotated) source to produce
  /// [renderedWidth]/[renderedHeight] — exposed so a renderer (e.g. the
  /// canvas widget) can size the *unrotated* source rectangle correctly
  /// (`sourceWidth * renderedScale`) and rotate it visually as a separate
  /// step, rather than needing to re-derive this factor itself. Scaling and
  /// rotation commute for a uniform scale, so "scale the raw rect, then
  /// rotate it on screen" produces the same bounding box as "rotate the raw
  /// rect, then scale that bounding box" — which is what FFmpeg's actual
  /// `rotate`-then-`scale` filter order does.
  final double renderedScale;

  /// The video's final rendered size once fit into the frame and scaled.
  final int renderedWidth;
  final int renderedHeight;

  /// Size/position of an intermediate canvas big enough to contain both the
  /// rendered video and the target frame window, whichever is larger on
  /// each axis — needed because zooming in past the frame's bounds (to
  /// crop out letterbox bars) makes the rendered video *larger* than the
  /// frame, which a plain `pad` filter (output must be >= input) cannot
  /// place directly.
  final int padWidth;
  final int padHeight;
  final int padX;
  final int padY;

  /// Where to crop the exact target-frame-sized window out of the padded
  /// canvas. Zero on both axes whenever the video fits inside the frame
  /// without cropping (the common, non-zoomed case) — cropping to the same
  /// size at offset zero is a no-op.
  final int cropX;
  final int cropY;
}

/// Pure geometry — no FFmpeg, no Flutter — so every placement combination
/// (rotation, zoom past the frame's bounds, off-center offsets) is
/// unit-testable without a device or the bundled ffmpeg.exe.
class FramePlacementMath {
  const FramePlacementMath._();

  static FramePlacement compute({
    required int sourceWidth,
    required int sourceHeight,
    required int frameWidth,
    required int frameHeight,
    required double scale,
    required double rotationDegrees,
    required double offsetXPercent,
    required double offsetYPercent,
  }) {
    final radians = rotationDegrees * math.pi / 180;
    final cosA = math.cos(radians).abs();
    final sinA = math.sin(radians).abs();

    // The enclosing bounding box of the source after rotation — mirrors
    // FFmpeg's own rotate filter's rotw()/roth() expressions exactly, so
    // this Dart computation and FFmpeg's actual output never disagree.
    final rotatedWidth = sourceWidth * cosA + sourceHeight * sinA;
    final rotatedHeight = sourceWidth * sinA + sourceHeight * cosA;

    // Scale that exactly fits the (rotated) video inside the frame with no
    // crop, then the user's manual zoom is applied on top of that.
    final fitScale = math.min(frameWidth / rotatedWidth, frameHeight / rotatedHeight);
    final renderedScale = fitScale * scale;
    final renderedWidth = rotatedWidth * renderedScale;
    final renderedHeight = rotatedHeight * renderedScale;

    // Top-left position (in frame-relative coordinates) so the video's
    // CENTER sits at (offsetXPercent, offsetYPercent) of the frame. This can
    // be negative, or the video can extend past the frame's far edge —
    // both are exactly what happens once the video is zoomed in past the
    // frame's bounds (cropping, not letterboxing).
    final x = frameWidth * offsetXPercent - renderedWidth / 2;
    final y = frameHeight * offsetYPercent - renderedHeight / 2;

    // An intermediate canvas spanning the union of [0, frameSize] and
    // [x, x + renderedSize] on each axis is always >= both the frame and
    // the rendered video, so `pad` (which requires output >= input) can
    // always place the video at a non-negative offset within it; `crop`
    // then cuts the exact frame-sized window back out at the matching
    // non-negative offset. This one formula handles every case uniformly:
    // video fully inside the frame (pad only, crop is a no-op), video
    // overflowing one or both edges (crop actually trims), no branching
    // needed between "letterbox" and "fill" — they're the same computation.
    final unionLeft = math.min(0.0, x);
    final unionTop = math.min(0.0, y);
    final padWidth = math.max(frameWidth.toDouble(), x + renderedWidth) - unionLeft;
    final padHeight = math.max(frameHeight.toDouble(), y + renderedHeight) - unionTop;

    return FramePlacement(
      rotatedWidth: rotatedWidth.round(),
      rotatedHeight: rotatedHeight.round(),
      renderedScale: renderedScale,
      renderedWidth: renderedWidth.round(),
      renderedHeight: renderedHeight.round(),
      padWidth: padWidth.round(),
      padHeight: padHeight.round(),
      padX: (x - unionLeft).round(),
      padY: (y - unionTop).round(),
      cropX: (-unionLeft).round(),
      cropY: (-unionTop).round(),
    );
  }
}
