import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/frame_filter_builder.dart';
import 'package:mediasplit_pro/domain/models/frame_config.dart';

void main() {
  const builder = FrameFilterBuilder();

  test('original mode produces no plan — the stream-copy fast path stays available', () {
    final plan = builder.build(
      const FrameConfig(),
      sourceWidth: 1920,
      sourceHeight: 1080,
    );

    expect(plan, isNull);
  });

  test('instagramReel mode builds scale/pad/crop without a rotate segment when rotation is zero', () {
    final plan = builder.build(
      const FrameConfig(mode: FrameSizeMode.instagramReel),
      sourceWidth: 1920,
      sourceHeight: 1080,
    );

    expect(plan, isNotNull);
    expect(plan!.filter, isNot(contains('rotate=')));
    expect(plan.filter, contains('scale=1080:608'));
    expect(plan.filter, contains('pad=1080:1920:0:656:color=black'));
    expect(plan.filter, contains('crop=1080:1920:0:0'));
    // Stage order matters: scale before pad before crop.
    expect(plan.filter.indexOf('scale='), lessThan(plan.filter.indexOf('pad=')));
    expect(plan.filter.indexOf('pad='), lessThan(plan.filter.indexOf('crop=')));
  });

  test('a non-zero rotation adds a rotate segment first, in radians, with the rotated bounding box', () {
    final plan = builder.build(
      const FrameConfig(mode: FrameSizeMode.instagramReel, rotationDegrees: 90),
      sourceWidth: 1920,
      sourceHeight: 1080,
    );

    expect(plan, isNotNull);
    expect(plan!.filter, startsWith('rotate='));
    expect(plan.filter, contains('rotate=1.570796:ow=1080:oh=1920:c=black'));
    expect(plan.filter.indexOf('rotate='), lessThan(plan.filter.indexOf('scale=')));
  });

  test('manual mode uses the configured width/height as the target frame', () {
    final plan = builder.build(
      const FrameConfig(mode: FrameSizeMode.manual, manualWidth: 720, manualHeight: 1280),
      sourceWidth: 1920,
      sourceHeight: 1080,
    );

    expect(plan, isNotNull);
    expect(plan!.filter, contains('crop=720:1280:0:0'));
  });
}
