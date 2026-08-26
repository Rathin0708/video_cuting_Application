import '../../core/ffmpeg_filter_escaping.dart';
import '../../domain/models/part_label_config.dart';

/// Builds the FFmpeg `drawtext` filter for the auto-incrementing "Part - N"
/// label (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md §4.3) — a second,
/// independent overlay from the main watermark, since it has its own
/// enabled flag, its own position, and (per §5) its own per-clip dynamic
/// text-file content. Pure string-building — no process execution, no
/// knowledge of which clip is being rendered — so every
/// position/size/opacity/canvas-size combination is unit-testable without
/// FFmpeg installed.
class PartLabelFilterBuilder {
  const PartLabelFilterBuilder({this.fontFilePath = r'C:\Windows\Fonts\arial.ttf'});

  /// Windows ships Arial on every install, matching [WatermarkFilterBuilder]'s
  /// own default — a user-selectable font is out of scope for this feature.
  final String fontFilePath;

  /// The literal text for [clipIndex] — the only thing that varies between
  /// clips of the same job; the position/size/opacity filter string itself
  /// stays constant across every clip (see `JobRunner`, which rewrites the
  /// text file's *content* per clip but builds this filter string once).
  String textFor(int clipIndex) => 'Part - $clipIndex';

  /// Returns null when the label is disabled — callers should skip adding
  /// this stage entirely. [canvasWidth]/[canvasHeight] are the *final*
  /// output frame's dimensions — the frame stage's own target size when
  /// active, or the source's own size otherwise — so the label's position
  /// is always relative to what actually ends up on screen, not a
  /// pre-frame-stage video that may get scaled/cropped afterward.
  String? build(
    PartLabelConfig config, {
    required String textFilePath,
    required int canvasWidth,
    required int canvasHeight,
  }) {
    if (!config.enabled) return null;

    final x = (canvasWidth * config.xPercent).round();
    final y = (canvasHeight * config.yPercent).round();

    return 'drawtext='
        "fontfile='${escapeFilterPath(fontFilePath)}':"
        "textfile='${escapeFilterPath(textFilePath)}':"
        'expansion=none:'
        'fontsize=${config.fontSize.round()}:'
        "fontcolor=white@${config.opacity.toStringAsFixed(2)}:"
        'x=$x-text_w/2:'
        'y=$y-text_h/2';
  }
}
