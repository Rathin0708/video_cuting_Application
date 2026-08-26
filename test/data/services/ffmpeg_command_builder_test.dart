import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/ffmpeg_command_builder.dart';
import 'package:mediasplit_pro/data/services/frame_filter_builder.dart';
import 'package:mediasplit_pro/data/services/watermark_filter_builder.dart';
import 'package:mediasplit_pro/domain/models/frame_config.dart';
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

  test('frame stage alone (no watermark) also switches to a re-encode with -vf', () {
    final framePlan = const FrameFilterBuilder().build(
      const FrameConfig(mode: FrameSizeMode.instagramReel),
      sourceWidth: 1920,
      sourceHeight: 1080,
    );

    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_001.mp4',
      framePlan: framePlan,
    );

    expect(args, isNot(contains('copy')));
    expect(args, containsAllInOrder(['-c:v', 'libx264']));
    final vfIndex = args.indexOf('-vf');
    expect(vfIndex, greaterThanOrEqualTo(0));
    expect(args[vfIndex + 1], contains('pad=1080:1920'));
  });

  test('frame stage + text watermark chain into a single -vf, frame first', () {
    final framePlan = const FrameFilterBuilder().build(
      const FrameConfig(mode: FrameSizeMode.instagramReel),
      sourceWidth: 1920,
      sourceHeight: 1080,
    );
    final watermarkPlan = const WatermarkFilterBuilder().build(
      const WatermarkConfig(enabled: true, type: WatermarkType.text, text: 'RathTech'),
      textFilePath: r'C:\Temp\wm.txt',
    );

    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_001.mp4',
      framePlan: framePlan,
      watermarkPlan: watermarkPlan,
    );

    final vfIndex = args.indexOf('-vf');
    expect(vfIndex, greaterThanOrEqualTo(0));
    final vf = args[vfIndex + 1];
    expect(vf.indexOf('pad='), lessThan(vf.indexOf('drawtext=')),
        reason: 'frame composition must happen before the watermark is drawn on the final canvas');
  });

  test('frame stage + image watermark splices the frame filter into the filter_complex graph', () {
    final framePlan = const FrameFilterBuilder().build(
      const FrameConfig(mode: FrameSizeMode.instagramReel),
      sourceWidth: 1920,
      sourceHeight: 1080,
    );
    final watermarkPlan = const WatermarkFilterBuilder().build(
      const WatermarkConfig(enabled: true, type: WatermarkType.image, imagePath: r'C:\logo.png'),
      textFilePath: r'C:\Temp\wm.txt',
    );

    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_001.mp4',
      framePlan: framePlan,
      watermarkPlan: watermarkPlan,
    );

    final graphIndex = args.indexOf('-filter_complex');
    expect(graphIndex, greaterThanOrEqualTo(0));
    final graph = args[graphIndex + 1];
    expect(graph, startsWith('[0:v]scale=1080:608'), reason: 'the frame stage runs on the raw main input first');
    expect(graph, contains('[framed]'));
    expect(graph, contains('[1:v][framed]scale2ref'), reason: 'the image overlay now reads the framed output, not the raw input');
    expect(graph, isNot(contains('[1:v][0:v]')), reason: 'the original [0:v] reference must be rewritten, not left dangling');
  });

  test('part label alone (no watermark, no frame) also switches to a re-encode with -vf', () {
    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_001.mp4',
      partLabelFilter: "drawtext=textfile='C:/Temp/partlabel.txt':x=10:y=20",
    );

    expect(args, isNot(contains('copy')));
    expect(args, containsAllInOrder(['-c:v', 'libx264']));
    final vfIndex = args.indexOf('-vf');
    expect(vfIndex, greaterThanOrEqualTo(0));
    expect(args[vfIndex + 1], contains('partlabel.txt'));
  });

  test('frame + text watermark + part label all chain into one -vf, part label last', () {
    final framePlan = const FrameFilterBuilder().build(
      const FrameConfig(mode: FrameSizeMode.instagramReel),
      sourceWidth: 1920,
      sourceHeight: 1080,
    );
    final watermarkPlan = const WatermarkFilterBuilder().build(
      const WatermarkConfig(enabled: true, type: WatermarkType.text, text: 'RathTech'),
      textFilePath: r'C:\Temp\wm.txt',
    );
    const partLabelFilter = "drawtext=textfile='C:/Temp/partlabel.txt':x=10:y=20";

    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_001.mp4',
      framePlan: framePlan,
      watermarkPlan: watermarkPlan,
      partLabelFilter: partLabelFilter,
    );

    final vf = args[args.indexOf('-vf') + 1];
    expect(vf.indexOf('pad='), lessThan(vf.indexOf('wm.txt')),
        reason: 'frame composition must happen before the watermark is drawn');
    expect(vf.indexOf('wm.txt'), lessThan(vf.indexOf('partlabel.txt')),
        reason: 'the part label must draw on top of everything else, last in the chain');
  });

  test('image watermark + part label: the label splices in after [outv] and becomes the new map target', () {
    final watermarkPlan = const WatermarkFilterBuilder().build(
      const WatermarkConfig(enabled: true, type: WatermarkType.image, imagePath: r'C:\logo.png'),
      textFilePath: r'C:\Temp\wm.txt',
    );
    const partLabelFilter = "drawtext=textfile='C:/Temp/partlabel.txt':x=10:y=20";

    final args = builder.buildSplitCommand(
      inputPath: r'C:\videos\Lecture.mp4',
      start: Duration.zero,
      duration: const Duration(seconds: 20),
      outputPath: r'C:\out\Lecture_001.mp4',
      watermarkPlan: watermarkPlan,
      partLabelFilter: partLabelFilter,
    );

    final graph = args[args.indexOf('-filter_complex') + 1];
    expect(graph, contains('[outv]$partLabelFilter[labeled]'));
    expect(args, containsAllInOrder(['-map', '[labeled]', '-map', '0:a?']));
    expect(args, isNot(containsAllInOrder(['-map', '[outv]'])),
        reason: 'the map target must switch to the labeled output, not still map the pre-label one');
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
