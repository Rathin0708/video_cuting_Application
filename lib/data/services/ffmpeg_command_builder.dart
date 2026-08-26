import 'frame_filter_builder.dart';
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
    FrameFilterPlan? framePlan,
    String? partLabelFilter,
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

    if (watermarkPlan == null && framePlan == null && partLabelFilter == null) {
      // Nothing to compose: stream-copy, no decode/encode — the fast path
      // (original PRD §19; docs/MEDIASPLIT_PRO_MASTER_SPEC.md §12).
      args.addAll(['-c', 'copy', '-avoid_negative_ts', 'make_zero']);
    } else {
      if (watermarkPlan?.filterComplex != null) {
        // Image watermark already needs a two-input filter_complex graph
        // that references the main video as `[0:v]` and produces `[outv]`.
        // When a frame stage is also active, it's spliced in as a
        // pre-filter on that same input — everything downstream (the image
        // overlay) then consumes the *framed* video instead of the raw
        // source. When the part label is also active, it's spliced in
        // *after* `[outv]`, and the final map target becomes its own
        // output label instead (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md §4.1).
        var graph = watermarkPlan!.filterComplex!;
        if (framePlan != null) {
          graph = '[0:v]${framePlan.filter}[framed];${graph.replaceFirst('[0:v]', '[framed]')}';
        }
        var mapArgs = watermarkPlan.mapArgs;
        if (partLabelFilter != null) {
          graph = '$graph;[outv]$partLabelFilter[labeled]';
          mapArgs = ['-map', '[labeled]', '-map', '0:a?'];
        }
        args.addAll(['-filter_complex', graph]);
        args.addAll(mapArgs);
      } else {
        // Simple case: frame stage, text watermark, and/or the part label,
        // chained with `,` into one -vf value (order matters — frame
        // composition first so later stages see the final canvas size;
        // the part label last so it draws on top of everything else).
        final vfParts = <String>[
          if (framePlan != null) framePlan.filter,
          if (watermarkPlan?.videoFilter != null) watermarkPlan!.videoFilter!,
          ?partLabelFilter,
        ];
        args.addAll(['-vf', vfParts.join(',')]);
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
