import '../../domain/models/media_file.dart';
import '../../domain/models/split_config.dart';

class ClipSpec {
  const ClipSpec({
    required this.index,
    required this.start,
    required this.duration,
    required this.outputFileName,
  });

  /// 1-based.
  final int index;
  final Duration start;
  final Duration duration;
  final String outputFileName;
}

/// Pure calculation of split points and output filenames
/// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §7). No FFmpeg/file-system calls here —
/// unit-testable without a device, per the architecture's Domain/Data split.
class SplitService {
  const SplitService();

  List<ClipSpec> planClips({required MediaFile source, required SplitConfig config}) {
    if (source.duration <= Duration.zero) return const [];
    return switch (config.method) {
      SplitMethod.byDuration => _planByDuration(source, config),
      SplitMethod.byParts => _planByParts(source, config),
    };
  }

  List<ClipSpec> _planByDuration(MediaFile source, SplitConfig config) {
    final clipMicros = config.duration!.inMicroseconds;
    if (clipMicros <= 0) return const [];

    final totalMicros = source.duration.inMicroseconds;
    final clipCount = (totalMicros / clipMicros).ceil();

    return List.generate(clipCount, (i) {
      final startMicros = clipMicros * i;
      final remainingMicros = totalMicros - startMicros;
      final durationMicros = remainingMicros < clipMicros ? remainingMicros : clipMicros;
      return ClipSpec(
        index: i + 1,
        start: Duration(microseconds: startMicros),
        duration: Duration(microseconds: durationMicros),
        outputFileName: _fileName(i + 1),
      );
    });
  }

  List<ClipSpec> _planByParts(MediaFile source, SplitConfig config) {
    final parts = config.numberOfParts!;
    if (parts <= 0) return const [];

    final totalMicros = source.duration.inMicroseconds;
    final baseMicros = totalMicros ~/ parts;
    final remainderMicros = totalMicros % parts;

    return List.generate(parts, (i) {
      final isLast = i == parts - 1;
      final durationMicros = baseMicros + (isLast ? remainderMicros : 0);
      return ClipSpec(
        index: i + 1,
        start: Duration(microseconds: baseMicros * i),
        duration: Duration(microseconds: durationMicros),
        outputFileName: _fileName(i + 1),
      );
    });
  }

  /// Sequential "Part-N" naming, e.g. Part-1.mp4 ... Part-360.mp4 — fixed
  /// naming convention for every split job, independent of the source
  /// filename or clip count (no zero-padding).
  ///
  /// Always .mp4, regardless of the source container: platforms like
  /// Instagram reject non-MP4 containers (e.g. .mkv) outright even when the
  /// underlying codec would otherwise play fine, so matching the source
  /// extension here previously produced clips real upload targets refuse.
  String _fileName(int index) => 'Part-$index.mp4';
}
