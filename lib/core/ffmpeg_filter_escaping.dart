/// Escapes a filesystem path for embedding in a single-quoted FFmpeg filter
/// value (`fontfile='...'`, `textfile='...'`). Colons and backslashes need
/// backslash-escaping even inside the quotes — an unescaped `:` breaks the
/// bundled ffmpeg.exe's option-value parsing entirely (verified directly
/// against it, see `WatermarkFilterBuilder`). Shared by every filter builder
/// that embeds a path this way ([WatermarkFilterBuilder], [PartLabelFilterBuilder])
/// so this verified-correct logic exists in exactly one place.
String escapeFilterPath(String path) => path.replaceAll('\\', '/').replaceAll(':', r'\:');
