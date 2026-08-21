import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/ffmpeg_command_builder.dart';
import 'package:mediasplit_pro/data/services/watermark_filter_builder.dart';
import 'package:mediasplit_pro/domain/models/watermark_config.dart';

void main() {
  const builder = FFmpegCommandBuilder();

  test('no watermark uses stream copy — the fast path with no re-encode', () {
    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: const Duration(seconds: 40),
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_002.mp4',
    );

    expect(args, containsAllInOrder(['-ss', '00:00:40.000', '-i', r'C:\videos\Lecture.mp4']));
    expect(args, containsAllInOrder(['-t', '00:00:20.000']));
    expect(args, contains('copy'));
    expect(args, isNot(contains('-vf')));
    expect(args, isNot(contains('-filter_complex')));
    expect(args.last, r'C:\out\Lecture_002.mp4');
  });

  test('text watermark switches to a re-encode with -vf and no stream copy', () {
    final plan = const WatermarkFilterBuilder().build(
      const WatermarkConfig(enabled: true, type: WatermarkType.text, text: 'RathTech'),
      textFilePath: r'C:\Temp\wm.txt',
    );

    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_001.mp4',
      watermarkPlan: plan,
    );

    expect(args, isNot(contains('copy')));
    expect(args, containsAllInOrder(['-c:v', 'libx264']));
    expect(args, contains('-vf'));
  });

  test('image watermark adds a second -i before -t and maps the filter_complex output', () {
    final plan = const WatermarkFilterBuilder().build(
      const WatermarkConfig(enabled: true, type: WatermarkType.image, imagePath: r'C:\logo.png'),
      textFilePath: r'C:\Temp\wm.txt',
    );

    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_001.mp4',
      watermarkPlan: plan,
    );

    final firstIInputIndex = args.indexOf('-i');
    final secondIInputIndex = args.indexOf('-i', firstIInputIndex + 1);
    final tIndex = args.indexOf('-t');
    expect(secondIInputIndex, greaterThan(firstIInputIndex));
    expect(tIndex, greaterThan(secondIInputIndex));
    expect(args, containsAllInOrder(['-map', '[outv]', '-map', '0:a?']));
  });

  test('arguments never embed a shell string — filenames with spaces stay one array element', () {
    final args = builder.buildSplitCommand(
      inputPath: r'C:\my videos\Lecture (final).mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 5),
      outputPath: r'C:\out\Lecture (final)_001.mp4',
    );

    expect(args, contains(r'C:\my videos\Lecture (final).mp4'));
    expect(args, contains(r'C:\out\Lecture (final)_001.mp4'));
  });
}
