/// Platform seam for invoking FFprobe. See ffmpeg_runner.dart for the
/// rationale — same subprocess-on-desktop / native-call-on-mobile split.
abstract class FFprobeRunner {
  /// Runs ffprobe against [filePath] with `-print_format json` and returns
  /// the raw JSON stdout for FFprobeService to parse.
  Future<String> probeJson(String filePath);
}
