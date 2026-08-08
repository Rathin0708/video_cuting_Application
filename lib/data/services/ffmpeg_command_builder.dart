import 'watermark_filter_builder.dart';

/// Builds the FFmpeg argument list for one split clip. Pure — no process
/// execution — so command shape is unit-testable without FFmpeg installed
/// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §7, §12).
///
/// Arguments are always returned as a list, never a shell string, matching
/// the command-injection guard documented on FFmpegRunner: file paths and
/// watermark text reach the process via argv, not string interpolation into
/// a shell.
class FFmpegCommandBuilder {
  const FFmpegCommandBuilder();

  List<String> buildSplitCommand({
    required String inputPath,
    required Duration start,
    required Duration duration,
    required String outputPath,
    WatermarkFilterPlan? watermarkPlan,
    String videoEncoder = 'libx264',
    String audioEncoder = 'aac',
  }) {
    final args = <String>[
      '-y',
      '-progress', 'pipe:1',
      '-ss', _formatTimestamp(start),
      '-i', inputPath,
      ...?watermarkPlan?.extraInputArgs,
      '-t', _formatTimestamp(duration),
    ];

    if (watermarkPlan == null) {
      // No watermark: stream-copy, no decode/encode — the fast path
      // (original PRD §19; docs/MEDIASPLIT_PRO_MASTER_SPEC.md §12).
      args.addAll(['-c', 'copy', '-avoid_negative_ts', 'make_zero']);
    } else {
      if (watermarkPlan.videoFilter != null) {
        args.addAll(['-vf', watermarkPlan.videoFilter!]);
      } else if (watermarkPlan.filterComplex != null) {
        args.addAll(['-filter_complex', watermarkPlan.filterComplex!]);
        args.addAll(watermarkPlan.mapArgs);
      }
      args.addAll(['-c:v', videoEncoder, '-preset', 'veryfast', '-c:a', audioEncoder]);
    }

    args.add(outputPath);
    return args;
  }

  String _formatTimestamp(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    final millis = d.inMilliseconds.remainder(1000);
    return '${two(hours)}:${two(minutes)}:${two(seconds)}.${millis.toString().padLeft(3, '0')}';
  }
}
