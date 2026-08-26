import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/part_label_filter_builder.dart';
import 'package:mediasplit_pro/domain/models/part_label_config.dart';

void main() {
  const builder = PartLabelFilterBuilder();
  const textFilePath = r'C:\Temp\mediasplit_pro_partlabel_job-1.txt';

  test('disabled label produces no filter — callers should skip this stage entirely', () {
    final filter = builder.build(
      const PartLabelConfig(enabled: false),
      textFilePath: textFilePath,
      canvasWidth: 1080,
      canvasHeight: 1920,
    );

    expect(filter, isNull);
  });

  test('textFor produces "Part - N" — spaced around the dash, no zero-padding', () {
    expect(builder.textFor(1), 'Part - 1');
    expect(builder.textFor(2), 'Part - 2');
    expect(builder.textFor(42), 'Part - 42');
  });

  test('builds a drawtext filter reading from the textfile, positioned by percent of the canvas', () {
    final filter = builder.build(
      const PartLabelConfig(enabled: true, xPercent: 0.5, yPercent: 0.9, fontSize: 32, opacity: 0.9),
      textFilePath: textFilePath,
      canvasWidth: 1080,
      canvasHeight: 1920,
    );

    expect(filter, isNotNull);
    expect(filter, startsWith('drawtext='));
    expect(filter, contains(r"textfile='C\:/Temp/mediasplit_pro_partlabel_job-1.txt'"));
    expect(filter, contains('expansion=none'));
    expect(filter, contains('fontsize=32'));
    expect(filter, contains('fontcolor=white@0.90'));
    expect(filter, contains('x=540-text_w/2')); // 1080 * 0.5
    expect(filter, contains('y=1728-text_h/2')); // 1920 * 0.9
  });

  test('the position expression scales with whatever canvas size is passed in', () {
    final filter = builder.build(
      const PartLabelConfig(enabled: true, xPercent: 0.25, yPercent: 0.75),
      textFilePath: textFilePath,
      canvasWidth: 800,
      canvasHeight: 600,
    );

    expect(filter, contains('x=200-text_w/2')); // 800 * 0.25
    expect(filter, contains('y=450-text_h/2')); // 600 * 0.75
  });
}
