import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/core/frame_placement_math.dart';

void main() {
  test('landscape source into a portrait frame: fits width exactly, letterboxes top/bottom', () {
    final placement = FramePlacementMath.compute(
      sourceWidth: 1920,
      sourceHeight: 1080,
      frameWidth: 1080,
      frameHeight: 1920,
      scale: 1.0,
      rotationDegrees: 0,
      offsetXPercent: 0.5,
      offsetYPercent: 0.5,
    );

    expect(placement.rotatedWidth, 1920);
    expect(placement.rotatedHeight, 1080);
    expect(placement.renderedScale, closeTo(0.5625, 0.0001)); // 1080 / 1920
    expect(placement.renderedWidth, 1080, reason: 'the narrower dimension of the frame is the fit-limiting one');
    expect(placement.renderedHeight, 608); // 1080 * (1080/1920) = 607.5, rounds to 608
    // renderedScale is meant to size the *unrotated* source rectangle for a
    // renderer (Phase 2's canvas widget) — with no rotation, that's just the
    // source's own dimensions scaled uniformly, matching renderedWidth/Height.
    expect((1920 * placement.renderedScale).round(), placement.renderedWidth);
    expect((1080 * placement.renderedScale).round(), placement.renderedHeight);
    expect(placement.padX, 0);
    expect(placement.padY, 656); // (1920 - 607.5) / 2, rounded
    expect(placement.padWidth, 1080);
    expect(placement.padHeight, 1920, reason: 'video fits within the frame on this axis — no crop needed');
    expect(placement.cropX, 0);
    expect(placement.cropY, 0);
  });

  test('rotating 90° swaps the bounding box, turning a perfect landscape-into-portrait mismatch into an exact fit', () {
    final placement = FramePlacementMath.compute(
      sourceWidth: 1920,
      sourceHeight: 1080,
      frameWidth: 1080,
      frameHeight: 1920,
      scale: 1.0,
      rotationDegrees: 90,
      offsetXPercent: 0.5,
      offsetYPercent: 0.5,
    );

    expect(placement.rotatedWidth, 1080);
    expect(placement.rotatedHeight, 1920);
    expect(placement.renderedWidth, 1080);
    expect(placement.renderedHeight, 1920, reason: 'after rotation the source is already frame-shaped — no letterboxing');
    expect(placement.padX, 0);
    expect(placement.padY, 0);
    expect(placement.cropX, 0);
    expect(placement.cropY, 0);
  });

  test('zooming in past the frame bounds crops instead of letterboxing (no black bars)', () {
    final placement = FramePlacementMath.compute(
      sourceWidth: 1920,
      sourceHeight: 1080,
      frameWidth: 1080,
      frameHeight: 1920,
      scale: 4.0, // pushes both rendered dimensions past the frame's own size
      rotationDegrees: 0,
      offsetXPercent: 0.5,
      offsetYPercent: 0.5,
    );

    expect(placement.renderedWidth, 4320);
    expect(placement.renderedHeight, 2430);
    // The video now fully covers (and overflows) the frame on both axes —
    // the padded canvas collapses to exactly the video's own size...
    expect(placement.padWidth, 4320);
    expect(placement.padHeight, 2430);
    expect(placement.padX, 0);
    expect(placement.padY, 0);
    // ...and the crop window is centered within it.
    expect(placement.cropX, 1620);
    expect(placement.cropY, 255);
    expect(placement.cropX + 1080 / 2, placement.padWidth / 2, reason: 'crop window is horizontally centered');
    expect(placement.cropY + 1920 / 2, placement.padHeight / 2, reason: 'crop window is vertically centered');
  });

  test('an off-center offset shifts the crop window accordingly, not just the pad position', () {
    final placement = FramePlacementMath.compute(
      sourceWidth: 1920,
      sourceHeight: 1080,
      frameWidth: 1080,
      frameHeight: 1920,
      scale: 1.0,
      rotationDegrees: 0,
      offsetXPercent: 0.5,
      offsetYPercent: 0.1, // near the top instead of centered
    );

    expect(placement.renderedWidth, 1080);
    expect(placement.renderedHeight, 608);
    // Near the top: y = 1920*0.1 - 608/2 = 192 - 304 = -112 (video's top edge
    // is above the frame's top edge — this axis needs a crop, not just pad).
    expect(placement.padY, 0);
    expect(placement.cropY, 112);
  });
}
