import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/domain/models/frame_config.dart';
import 'package:mediasplit_pro/domain/models/part_label_config.dart';
import 'package:mediasplit_pro/presentation/watermark_config/frame_canvas_editor.dart';

void main() {
  Widget harness({
    FrameConfig frameConfig = const FrameConfig(mode: FrameSizeMode.instagramReel),
    PartLabelConfig partLabelConfig = const PartLabelConfig(),
    ValueChanged<FrameConfig>? onChanged,
    ValueChanged<PartLabelConfig>? onPartLabelChanged,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: FrameCanvasEditor(
          frameConfig: frameConfig,
          sourceWidth: 1920,
          sourceHeight: 1080,
          frameWidth: 1080,
          frameHeight: 1920,
          onChanged: onChanged ?? (_) {},
          partLabelConfig: partLabelConfig,
          onPartLabelChanged: onPartLabelChanged ?? (_) {},
        ),
      ),
    );
  }

  testWidgets('dragging right and down moves the offset in that direction', (tester) async {
    FrameConfig? updated;
    await tester.pumpWidget(harness(onChanged: (config) => updated = config));

    await tester.drag(find.byKey(const Key('frameCanvasGestureDetector')), const Offset(20, 30));
    await tester.pump();

    final result = updated;
    expect(result, isNotNull);
    expect(result!.offsetXPercent, greaterThan(0.5), reason: 'dragging right increases the X offset');
    expect(result.offsetYPercent, greaterThan(0.5), reason: 'dragging down increases the Y offset');
  });

  testWidgets('dragging left and up moves the offset in that direction', (tester) async {
    FrameConfig? updated;
    await tester.pumpWidget(harness(onChanged: (config) => updated = config));

    await tester.drag(find.byKey(const Key('frameCanvasGestureDetector')), const Offset(-20, -30));
    await tester.pump();

    final result = updated;
    expect(result, isNotNull);
    expect(result!.offsetXPercent, lessThan(0.5));
    expect(result.offsetYPercent, lessThan(0.5));
  });

  testWidgets('the rotation slider updates rotationDegrees', (tester) async {
    FrameConfig? updated;
    await tester.pumpWidget(harness(onChanged: (config) => updated = config));

    await tester.drag(find.byType(Slider), const Offset(50, 0));
    await tester.pump();

    expect(updated, isNotNull);
    expect(updated!.rotationDegrees, isNot(0));
  });

  testWidgets('the part label preview is hidden when disabled', (tester) async {
    await tester.pumpWidget(harness());

    expect(find.text('Part - 1'), findsNothing);
    expect(find.byKey(const Key('partLabelGestureDetector')), findsNothing);
  });

  testWidgets('dragging starting at the label preview moves the label, not the video', (tester) async {
    PartLabelConfig? updatedLabel;
    FrameConfig? updatedFrame;
    await tester.pumpWidget(harness(
      partLabelConfig: const PartLabelConfig(enabled: true),
      onChanged: (config) => updatedFrame = config,
      onPartLabelChanged: (config) => updatedLabel = config,
    ));

    expect(find.text('Part - 1'), findsOneWidget);

    // Starting the drag ON the label preview (rather than elsewhere on the
    // canvas) must route to the label, not the video box underneath it —
    // the two share one GestureDetector precisely so this can't ambiguously
    // go to both (see _FrameCanvasEditorState's doc comment). The label
    // text itself is intentionally non-hit-testable (IgnorePointer) so the
    // shared detector underneath is what actually receives the drag —
    // `find.text` is only used here to locate its on-screen position.
    await tester.drag(find.text('Part - 1'), const Offset(20, -30), warnIfMissed: false);
    await tester.pump();

    final label = updatedLabel;
    expect(label, isNotNull);
    expect(label!.enabled, isTrue, reason: 'dragging must not accidentally toggle the label off');
    expect(label.xPercent, greaterThan(0.5), reason: 'dragging right increases the X position');
    expect(label.yPercent, lessThan(0.9), reason: 'dragging up decreases the Y position');
    expect(updatedFrame, isNull, reason: 'dragging the label must not also move the video box');
  });

  testWidgets('dragging away from the label still moves the video box', (tester) async {
    PartLabelConfig? updatedLabel;
    FrameConfig? updatedFrame;
    await tester.pumpWidget(harness(
      partLabelConfig: const PartLabelConfig(enabled: true, xPercent: 0.5, yPercent: 0.9),
      onChanged: (config) => updatedFrame = config,
      onPartLabelChanged: (config) => updatedLabel = config,
    ));

    // The canvas's own top-left corner is far from the label's default
    // bottom-center position, so a drag starting there must target the
    // video box, not the label.
    await tester.dragFrom(tester.getTopLeft(find.byKey(const Key('frameCanvasGestureDetector'))) + const Offset(5, 5), const Offset(20, 30));
    await tester.pump();

    expect(updatedFrame, isNotNull);
    expect(updatedLabel, isNull, reason: 'dragging far from the label must not move it');
  });
}
