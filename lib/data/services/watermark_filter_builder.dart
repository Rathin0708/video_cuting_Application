import '../../domain/models/watermark_config.dart';

class WatermarkFilterPlan {
  const WatermarkFilterPlan({
    this.extraInputArgs = const [],
    this.videoFilter,
    this.filterComplex,
    this.mapArgs = const [],
  });

  /// Extra `-i <path>` style args needed before the filter (image watermark only).
  final List<String> extraInputArgs;

  /// Set for text watermarks: a `-vf` filter string applied directly to the single input.
  final String? videoFilter;

  /// Set for image watermarks: a `-filter_complex` graph combining two inputs.
  final String? filterComplex;

  /// `-map` args required when [filterComplex] produces labeled outputs.
  final List<String> mapArgs;
}

/// Translates a [WatermarkConfig] into FFmpeg filter arguments
/// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §7). Pure string-building — no
/// process execution — so every position/opacity/scale combination is
/// unit-testable without FFmpeg installed.
class WatermarkFilterBuilder {
  const WatermarkFilterBuilder({this.fontFilePath = r'C:\Windows\Fonts\arial.ttf'});

  /// Windows ships Arial on every install; a user-selectable font is out of
  /// scope for V1.0 (original PRD §15 lists only text/size/opacity/position/margin).
  final String fontFilePath;

  /// The content a caller must write to [build]'s `textFilePath` before
  /// running the plan it returns — null when this config doesn't need a
  /// text file at all (disabled, or an image watermark). Kept separate from
  /// [build] so callers never have to reach into [WatermarkConfig]'s fields
  /// themselves to decide whether a text file is needed.
  String? textFileContent(WatermarkConfig config) {
    if (!config.enabled || config.type != WatermarkType.text) return null;
    return config.text ?? '';
  }

  /// Returns null when the watermark is disabled — callers should skip
  /// adding any filter args and use the stream-copy fast path
  /// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §12, §19 of the original PRD).
  ///
  /// [textFilePath] is only used for text watermarks (ignored otherwise) —
  /// it must already contain this config's [textFileContent] by the time
  /// the returned plan's command runs.
  WatermarkFilterPlan? build(WatermarkConfig config, {required String textFilePath}) {
    if (!config.enabled) return null;
    return config.type == WatermarkType.text ? _buildText(config, textFilePath) : _buildImage(config);
  }

  WatermarkFilterPlan _buildText(WatermarkConfig config, String textFilePath) {
    final (xExpr, yExpr) = _positionExpressions(
      config.position,
      boxW: 'text_w',
      boxH: 'text_h',
      frameW: 'w',
      frameH: 'h',
      margin: config.marginPx,
    );

    // The watermark text is read from a file (`textfile=`) rather than
    // embedded as a `text='...'` literal: FFmpeg's filter-string quoting
    // has no reliable way to escape a literal `'` in an inline value once
    // the text contains more than one of them (verified against the
    // bundled ffmpeg.exe — every backslash/quote escaping scheme tried
    // silently dropped extra apostrophes). Reading raw file bytes sidesteps
    // that whole class of escaping bugs. `expansion=none` disables
    // drawtext's own strftime/`%{...}` interpolation of the text, since a
    // stray `%` (e.g. "50% off") would otherwise be parsed as one of those
    // and fail at filter-run time.
    final filter = 'drawtext='
        "fontfile='${_escapePath(fontFilePath)}':"
        "textfile='${_escapePath(textFilePath)}':"
        'expansion=none:'
        'fontsize=${config.fontSize.round()}:'
        "fontcolor=white@${config.opacity.toStringAsFixed(2)}:"
        'x=$xExpr:y=$yExpr';

    return WatermarkFilterPlan(videoFilter: filter);
  }

  WatermarkFilterPlan _buildImage(WatermarkConfig config) {
    final (xExpr, yExpr) = _positionExpressions(
      config.position,
      boxW: 'overlay_w',
      boxH: 'overlay_h',
      frameW: 'main_w',
      frameH: 'main_h',
      margin: config.marginPx,
    );

    // scale2ref sizes the watermark relative to the *main* video's width
    // (config.scalePercent is "% of frame width", original PRD §18) — a
    // plain `scale` filter on the watermark input only has access to its
    // own dimensions, which is not what "% of frame width" means.
    final scaleFraction = (config.scalePercent / 100).toStringAsFixed(4);
    final filterComplex = '[1:v][0:v]scale2ref=w=main_w*$scaleFraction:h=ow/mdar[wm][base];'
        '[wm]format=rgba,colorchannelmixer=aa=${config.opacity.toStringAsFixed(2)}[wmalpha];'
        '[base][wmalpha]overlay=$xExpr:$yExpr[outv]';

    return WatermarkFilterPlan(
      extraInputArgs: ['-i', config.imagePath ?? ''],
      filterComplex: filterComplex,
      mapArgs: ['-map', '[outv]', '-map', '0:a?'],
    );
  }

  (String, String) _positionExpressions(
    WatermarkPosition position, {
    required String boxW,
    required String boxH,
    required String frameW,
    required String frameH,
    required double margin,
  }) {
    final m = margin.round();
    final left = '$m';
    final right = '$frameW-$boxW-$m';
    final centerX = '($frameW-$boxW)/2';
    final top = '$m';
    final bottom = '$frameH-$boxH-$m';
    final centerY = '($frameH-$boxH)/2';

    return switch (position) {
      WatermarkPosition.topLeft => (left, top),
      WatermarkPosition.topCenter => (centerX, top),
      WatermarkPosition.topRight => (right, top),
      WatermarkPosition.centerLeft => (left, centerY),
      WatermarkPosition.center => (centerX, centerY),
      WatermarkPosition.centerRight => (right, centerY),
      WatermarkPosition.bottomLeft => (left, bottom),
      WatermarkPosition.bottomCenter => (centerX, bottom),
      WatermarkPosition.bottomRight => (right, bottom),
    };
  }

  /// Escapes a filesystem path for embedding in a single-quoted filter value
  /// (`fontfile='...'`, `textfile='...'`). Colons and backslashes need
  /// backslash-escaping even inside the quotes — an unescaped `:` breaks
  /// the bundled ffmpeg.exe's option-value parsing entirely (verified
  /// directly against it). Both paths this builder uses are ones the app
  /// controls (the hardcoded system font, and a temp file it wrote itself),
  /// so unlike arbitrary watermark text there's no literal-quote case to
  /// worry about here.
  String _escapePath(String path) {
    return path.replaceAll('\\', '/').replaceAll(':', r'\:');
  }
}
