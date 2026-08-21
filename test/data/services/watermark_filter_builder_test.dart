import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/watermark_filter_builder.dart';
import 'package:mediasplit_pro/domain/models/watermark_config.dart';

void main() {
  const builder = WatermarkFilterBuilder();
  const textFilePath = r'C:\Temp\mediasplit_pro_watermark_job-1.txt';

  test('disabled watermark produces no filter plan (stream-copy fast path stays available)', () {
    expect(builder.build(const WatermarkConfig(enabled: false), textFilePath: textFilePath), isNull);
  });

  group('textFileContent', () {
    test('null when disabled', () {
      expect(builder.textFileContent(const WatermarkConfig(enabled: false)), isNull);
    });

    test('null for an image watermark', () {
      expect(
        builder.textFileContent(const WatermarkConfig(enabled: true, type: WatermarkType.image)),
        isNull,
      );
    });

    test('the raw watermark text, completely unescaped — it becomes file content, not a filter-string literal', () {
      // No escaping needed for apostrophes, colons, percent signs, etc. once
      // the text is read from a file instead of embedded inline (verified
      // against the bundled ffmpeg.exe: no backslash/quote scheme handled
      // more than one embedded apostrophe correctly, but textfile= renders
      // every case — including several apostrophes in the same string —
      // correctly).
      const raw = "It's Bob's 'famous' 50% off: C:\\Data";
      expect(
        builder.textFileContent(const WatermarkConfig(enabled: true, type: WatermarkType.text, text: raw)),
        raw,
      );
    });
  });

  group('text watermark', () {
    test('bottomRight position with default margin', () {
      final plan = builder.build(
        const WatermarkConfig(
          enabled: true,
          type: WatermarkType.text,
          text: 'RathTech',
          position: WatermarkPosition.bottomRight,
          opacity: 0.7,
          marginPx: 24,
        ),
        textFilePath: textFilePath,
      );

      expect(plan, isNotNull);
      expect(plan!.videoFilter, contains(r"textfile='C\:/Temp/mediasplit_pro_watermark_job-1.txt'"));
      expect(plan.videoFilter, contains('expansion=none'), reason: 'disables strftime/%{...} interpolation');
      expect(plan.videoFilter, contains('x=w-text_w-24'));
      expect(plan.videoFilter, contains('y=h-text_h-24'));
      expect(plan.videoFilter, contains('fontcolor=white@0.70'));
      expect(plan.filterComplex, isNull);
      expect(plan.extraInputArgs, isEmpty);
    });

    test('center position uses centering expressions on both axes', () {
      final plan = builder.build(
        const WatermarkConfig(enabled: true, type: WatermarkType.text, text: 'x', position: WatermarkPosition.center),
        textFilePath: textFilePath,
      );

      expect(plan!.videoFilter, contains('x=(w-text_w)/2'));
      expect(plan.videoFilter, contains('y=(h-text_h)/2'));
    });

    test('the textfile path is escaped (colon/backslash), not the watermark text itself', () {
      final plan = builder.build(
        const WatermarkConfig(enabled: true, type: WatermarkType.text, text: "It's a test — 50% off"),
        textFilePath: r'D:\Temp\some folder\wm.txt',
      );

      expect(plan!.videoFilter, contains(r"textfile='D\:/Temp/some folder/wm.txt'"));
    });
  });

  group('image watermark', () {
    test('produces a two-input filter_complex with scale2ref relative to the main frame', () {
      final plan = builder.build(
        const WatermarkConfig(
          enabled: true,
          type: WatermarkType.image,
          imagePath: 'C:\\logo.png',
          position: WatermarkPosition.topLeft,
          scalePercent: 15,
          opacity: 0.7,
          marginPx: 10,
        ),
        textFilePath: textFilePath,
      );

      expect(plan, isNotNull);
      expect(plan!.extraInputArgs, ['-i', 'C:\\logo.png']);
      expect(plan.videoFilter, isNull);
      expect(plan.filterComplex, contains('scale2ref=w=main_w*0.1500'));
      expect(plan.filterComplex, contains('colorchannelmixer=aa=0.70'));
      expect(plan.filterComplex, contains('overlay=10:10[outv]'));
      expect(plan.mapArgs, ['-map', '[outv]', '-map', '0:a?']);
    });

    test('bottomRight position expression references overlay/main dimensions', () {
      final plan = builder.build(
        const WatermarkConfig(
          enabled: true,
          type: WatermarkType.image,
          imagePath: 'C:\\logo.png',
          position: WatermarkPosition.bottomRight,
          marginPx: 20,
        ),
        textFilePath: textFilePath,
      );

      expect(plan!.filterComplex, contains('overlay=main_w-overlay_w-20:main_h-overlay_h-20[outv]'));
    });
  });
}
