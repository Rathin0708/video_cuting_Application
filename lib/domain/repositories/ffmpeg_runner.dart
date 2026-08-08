/// Platform seam for invoking FFmpeg. Desktop implements this over a subprocess
/// (`dart:io Process`); a future mobile implementation would call a bundled
/// native library through a platform channel instead. Callers in the Data and
/// Domain layers must depend only on this interface, never on `Process` directly,
/// so mobile support (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §6.2) is a new
/// implementation of this contract rather than a rewrite of SplitService/WatermarkService.
abstract class FFmpegRunner {
  /// Starts FFmpeg with [args]. Arguments are passed as a list, never
  /// interpolated into a shell string, so user-supplied text (watermark
  /// text, file names) cannot be used for command injection.
  FFmpegProcess start(List<String> args);
}

abstract class FFmpegProcess {
  /// Combined stdout/stderr lines, used to parse `-progress pipe:1` output.
  Stream<String> get output;

  Future<int> get exitCode;

  /// Terminates the process. Callers are responsible for discarding any
  /// partial output file this process was writing to.
  void cancel();
}
