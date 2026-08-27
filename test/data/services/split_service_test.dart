import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/split_service.dart';
import 'package:mediasplit_pro/domain/models/media_file.dart';
import 'package:mediasplit_pro/domain/models/split_config.dart';

MediaFile _mediaFile({required Duration duration, String name = 'Video.mp4'}) {
  return MediaFile(
    path: 'C:\\videos\\$name',
    name: name,
    sizeBytes: 1000,
    duration: duration,
    width: 1920,
    height: 1080,
    videoCodec: 'h264',
    audioCodec: 'aac',
    frameRate: 30,
    bitrateBps: 5000000,
  );
}

void main() {
  const service = SplitService();

  group('planClips — byDuration', () {
    test('exact multiple produces the expected clip count (2h / 20s = 360 clips)', () {
      final source = _mediaFile(duration: const Duration(hours: 2));
      final clips = service.planClips(
        source: source,
        config: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 20)),
      );

      expect(clips.length, 360);
      expect(clips.first.outputFileName, 'Part-1.mp4');
      expect(clips.last.outputFileName, 'Part-360.mp4');
      expect(clips.last.duration, const Duration(seconds: 20));
      // Every clip's start+duration should tile the source with no gaps or overlaps.
      final totalCovered = clips.fold<Duration>(Duration.zero, (sum, c) => sum + c.duration);
      expect(totalCovered, source.duration);
    });

    test('remainder produces a shorter final clip, not a dropped or overlong one', () {
      final source = _mediaFile(duration: const Duration(seconds: 100));
      final clips = service.planClips(
        source: source,
        config: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 30)),
      );

      expect(clips.length, 4);
      expect(clips[0].duration, const Duration(seconds: 30));
      expect(clips[1].duration, const Duration(seconds: 30));
      expect(clips[2].duration, const Duration(seconds: 30));
      expect(clips[3].duration, const Duration(seconds: 10));
      expect(clips[3].start, const Duration(seconds: 90));
    });
  });

  group('planClips — byParts', () {
    test('even division produces equal-length parts', () {
      final source = _mediaFile(duration: const Duration(hours: 2));
      final clips = service.planClips(
        source: source,
        config: const SplitConfig(method: SplitMethod.byParts, numberOfParts: 100),
      );

      expect(clips.length, 100);
      for (final clip in clips) {
        expect(clip.duration, const Duration(seconds: 72));
      }
    });

    test('uneven division puts the remainder on the final part, sum equals total duration', () {
      final source = _mediaFile(duration: const Duration(seconds: 100));
      final clips = service.planClips(
        source: source,
        config: const SplitConfig(method: SplitMethod.byParts, numberOfParts: 3),
      );

      expect(clips.length, 3);
      // Remainder handling is microsecond-precise, not rounded to whole seconds:
      // 100s / 3 leaves a 1-microsecond remainder, tacked onto the final part.
      expect(clips[0].duration, const Duration(microseconds: 33333333));
      expect(clips[1].duration, const Duration(microseconds: 33333333));
      expect(clips[2].duration, const Duration(microseconds: 33333334));
      final totalCovered = clips.fold<Duration>(Duration.zero, (sum, c) => sum + c.duration);
      expect(totalCovered, source.duration);
    });

    test('sequential Part-N naming has no zero-padding, even for large part counts', () {
      final source = _mediaFile(duration: const Duration(hours: 10));
      final clips = service.planClips(
        source: source,
        config: const SplitConfig(method: SplitMethod.byParts, numberOfParts: 1200),
      );

      expect(clips.length, 1200);
      expect(clips.first.outputFileName, 'Part-1.mp4');
      expect(clips[1].outputFileName, 'Part-2.mp4');
      expect(clips.last.outputFileName, 'Part-1200.mp4');
    });

    test('naming is independent of the source filename, and always .mp4 even for a non-mp4 source', () {
      final source = _mediaFile(duration: const Duration(seconds: 40), name: 'Wedding_Video.mkv');
      final clips = service.planClips(
        source: source,
        config: const SplitConfig(method: SplitMethod.byParts, numberOfParts: 2),
      );

      // Output is always .mp4 regardless of the source container: platforms
      // like Instagram reject non-MP4 containers (e.g. .mkv) outright.
      expect(clips.first.outputFileName, 'Part-1.mp4');
      expect(clips.last.outputFileName, 'Part-2.mp4');
    });
  });

  test('zero-duration source produces no clips instead of throwing', () {
    final source = _mediaFile(duration: Duration.zero);
    final clips = service.planClips(
      source: source,
      config: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 20)),
    );
    expect(clips, isEmpty);
  });
}
