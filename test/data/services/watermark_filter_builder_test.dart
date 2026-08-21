import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/watermark_filter_builder.dart';
import 'package:mediasplit_pro/domain/models/watermark_config.dart';

void main() {
  const builder = WatermarkFilterBuilder();

  test('disabled watermark produces no filter plan (stream-copy fast path stays available)', () {
    expect(builder.build(const WatermarkConfig(enabled: false)), isNull);
  });

  group('text watermark', () {
    test('bottomRight position with default margin', () {
      final plan = builder.build(const WatermarkConfig(
        enabled: true,
        type: WatermarkType.text,
        text: 'RathTech',
        position: WatermarkPosition.bottomRight,
        opacity: 0.7,
        marginPx: 24,
      ));

      expect(plan, isNotNull);
      expect(plan!.videoFilter, contains("text='RathTech'"));
      expect(plan.videoFilter, contains('x=w-text_w-24'));
      expect(plan.videoFilter, contains('y=h-text_h-24'));
      expect(plan.videoFilter, contains('fontcolor=white@0.70'));
      expect(plan.filterComplex, isNull);
      expect(plan.extraInputArgs, isEmpty);
    });

    test('center position uses centering expressions on both axes', () {
      final plan = builder.build(const WatermarkConfig(
        enabled: true,
        type: WatermarkType.text,
        text: 'x',
        position: WatermarkPosition.center,
      ));

      expect(plan!.videoFilter, contains('x=(w-text_w)/2'));
      expect(plan.videoFilter, contains('y=(h-text_h)/2'));
    });

    test('colons and backslashes are backslash-escaped even inside the quoted value', () {
      final plan = builder.build(const WatermarkConfig(
        enabled: true,
        type: WatermarkType.text,
        text: r'10:30 C:\clips',
      ));

      // Verified against the bundled ffmpeg.exe: an unescaped ':' inside
      // the quotes breaks its option-value parsing outright.
      expect(plan!.videoFilter, contains(r"text='10\:30 C\:\\clips'"));
    });

    test('a single quote closes/escapes/reopens the quoted value instead of a bare backslash-quote', () {
      final plan = builder.build(const WatermarkConfig(
        enabled: true,
        type: WatermarkType.text,
        text: "It's a test",
      ));

      expect(plan!.videoFilter, contains(r"text='It'\''s a test'"));
    });
  });

  group('image watermark', () {
    test('produces a two-input filter_complex with scale2ref relative to the main frame', () {
      final plan = builder.build(const WatermarkConfig(
        enabled: true,
        type: WatermarkType.image,
        imagePath: 'C:\\logo.png',
        position: WatermarkPosition.topLeft,
        scalePercent: 15,
        opacity: 0.7,
        marginPx: 10,
      ));

      expect(plan, isNotNull);
      expect(plan!.extraInputArgs, ['-i', 'C:\\logo.png']);
      expect(plan.videoFilter, isNull);
      expect(plan.filterComplex, contains('scale2ref=w=main_w*0.1500'));
      expect(plan.filterComplex, contains('colorchannelmixer=aa=0.70'));
      expect(plan.filterComplex, contains('overlay=10:10[outv]'));
      expect(plan.mapArgs, ['-map', '[outv]', '-map', '0:a?']);
    });

    test('bottomRight position expression references overlay/main dimensions', () {
      final plan = builder.build(const WatermarkConfig(
        enabled: true,
        type: WatermarkType.image,
        imagePath: 'C:\\logo.png',
        position: WatermarkPosition.bottomRight,
        marginPx: 20,
      ));

      expect(plan!.filterComplex, contains('overlay=main_w-overlay_w-20:main_h-overlay_h-20[outv]'));
    });
  });
}
