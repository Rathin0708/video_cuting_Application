import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/domain/models/frame_config.dart';
import 'package:mediasplit_pro/domain/models/part_label_config.dart';
import 'package:mediasplit_pro/domain/models/split_config.dart';
import 'package:mediasplit_pro/domain/models/watermark_config.dart';
import 'package:mediasplit_pro/presentation/output_config/config_summary.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('defaults show Original frame size and both features disabled', (tester) async {
    await tester.pumpWidget(wrap(const ConfigSummary(
      fileName: 'Lecture.mp4',
      splitConfig: SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 20)),
      watermarkConfig: WatermarkConfig(enabled: false),
    )));

    expect(find.text('Original (no resize)'), findsOneWidget);
    expect(find.text('Disabled'), findsNWidgets(2)); // watermark row + part-number row
  });

  testWidgets('shows the chosen frame size and part-label state', (tester) async {
    await tester.pumpWidget(wrap(const ConfigSummary(
      fileName: 'Lecture.mp4',
      splitConfig: SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 20)),
      watermarkConfig: WatermarkConfig(enabled: false),
      frameConfig: FrameConfig(mode: FrameSizeMode.instagramReel),
      partLabelConfig: PartLabelConfig(enabled: true),
    )));

    expect(find.text('Instagram Reel (1080 × 1920)'), findsOneWidget);
    expect(find.text('Enabled ("Part - 1", "Part - 2", ...)'), findsOneWidget);
  });

  testWidgets('manual frame size shows the exact configured dimensions', (tester) async {
    await tester.pumpWidget(wrap(const ConfigSummary(
      fileName: 'Lecture.mp4',
      splitConfig: SplitConfig(method: SplitMethod.byParts, numberOfParts: 5),
      watermarkConfig: WatermarkConfig(enabled: false),
      frameConfig: FrameConfig(mode: FrameSizeMode.manual, manualWidth: 720, manualHeight: 1280),
    )));

    expect(find.text('Manual (720 × 1280)'), findsOneWidget);
  });
}
