import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/domain/models/frame_config.dart';
import 'package:mediasplit_pro/presentation/watermark_config/frame_canvas_editor.dart';

void main() {
  Future<FrameConfig?> pumpAndDrag(
    WidgetTester tester, {
    required FrameConfig frameConfig,
    required Offset drag,
  }) async {
    FrameConfig? updated;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FrameCanvasEditor(
            frameConfig: frameConfig,
            sourceWidth: 1920,
            sourceHeight: 1080,
            onChanged: (config) => updated = config,
          ),
        ),
      ),
    );

    await tester.drag(find.byKey(const Key('frameCanvasGestureDetector')), drag);
    await tester.pump();
    return updated;
  }

  testWidgets('dragging right and down moves the offset in that direction', (tester) async {
    final updated = await pumpAndDrag(
      tester,
      frameConfig: const FrameConfig(mode: FrameSizeMode.instagramReel),
      drag: const Offset(20, 30),
    );

    expect(updated, isNotNull);
    expect(updated!.offsetXPercent, greaterThan(0.5), reason: 'dragging right increases the X offset');
    expect(updated.offsetYPercent, greaterThan(0.5), reason: 'dragging down increases the Y offset');
  });

  testWidgets('dragging left and up moves the offset in that direction', (tester) async {
    final updated = await pumpAndDrag(
      tester,
      frameConfig: const FrameConfig(mode: FrameSizeMode.instagramReel),
      drag: const Offset(-20, -30),
    );

    expect(updated, isNotNull);
    expect(updated!.offsetXPercent, lessThan(0.5));
    expect(updated.offsetYPercent, lessThan(0.5));
  });

  testWidgets('the rotation slider updates rotationDegrees', (tester) async {
    FrameConfig? updated;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FrameCanvasEditor(
            frameConfig: const FrameConfig(mode: FrameSizeMode.instagramReel),
            sourceWidth: 1920,
            sourceHeight: 1080,
            onChanged: (config) => updated = config,
          ),
        ),
      ),
    );

    await tester.drag(find.byType(Slider), const Offset(50, 0));
    await tester.pump();

    expect(updated, isNotNull);
    expect(updated!.rotationDegrees, isNot(0));
  });

  testWidgets('original mode renders nothing — no frame to place a video into', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FrameCanvasEditor(
            frameConfig: FrameConfig(),
            sourceWidth: 1920,
            sourceHeight: 1080,
            onChanged: _noop,
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('frameCanvasGestureDetector')), findsNothing);
    expect(find.byType(Slider), findsNothing);
  });
}

void _noop(FrameConfig _) {}
