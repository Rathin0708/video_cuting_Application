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

  /// Returns null when the watermark is disabled — callers should skip
  /// adding any filter args and use the stream-copy fast path
  /// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §12, §19 of the original PRD).
  WatermarkFilterPlan? build(WatermarkConfig config) {
    if (!config.enabled) return null;
    return config.type == WatermarkType.text ? _buildText(config) : _buildImage(config);
  }

  WatermarkFilterPlan _buildText(WatermarkConfig config) {
    final (xExpr, yExpr) = _positionExpressions(
      config.position,
      boxW: 'text_w',
      boxH: 'text_h',
      frameW: 'w',
      frameH: 'h',
      margin: config.marginPx,
    );

    final filter = 'drawtext='
        "fontfile='${_escapePath(fontFilePath)}':"
        "text='${_escapeFilterText(config.text ?? '')}':"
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

  /// Every value this builds is wrapped in single quotes by the caller
  /// (`text='...'`, `fontfile='...'`). Colons and backslashes still need
  /// backslash-escaping even inside the quotes (an unescaped `:` breaks the
  /// bundled ffmpeg.exe's option-value parsing entirely), but `'` -> `\'`
  /// does *not* escape a literal quote the same way — verified against the
  /// bundled ffmpeg.exe: it silently drops the character instead of
  /// embedding it. The only way to embed a literal `'` is to close the
  /// quote, emit a backslash-escaped quote in the (unquoted) gap, and
  /// reopen: `'` -> `'\''`. Must run last so it doesn't re-escape the
  /// backslash the previous replacements just inserted.
  String _escapeFilterText(String value) {
    return value
        .replaceAll('\\', r'\\')
        .replaceAll(':', r'\:')
        .replaceAll("'", r"'\''");
  }

  String _escapePath(String path) {
    return _escapeFilterText(path.replaceAll('\\', '/'));
  }
}
