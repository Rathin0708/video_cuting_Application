import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/frame_placement_math.dart';
import '../../domain/models/frame_config.dart';

/// Visual placement editor for Phase 2 of
/// docs/WATERMARK_FRAME_PLACEMENT_PLAN.md — replaces Phase 1's plain
/// Offset X/Y/Scale/Rotation numeric fields with a live preview: an outer
/// box for the target frame and an inner black box for the source video's
/// real aspect ratio, positioned/scaled/rotated exactly as
/// [FramePlacementMath] (shared with [FrameFilterBuilder]) computes it —
/// what's drawn here can never drift from what FFmpeg actually renders.
///
/// This is a mouse/keyboard desktop app, not a touchscreen — true
/// simultaneous pinch-zoom and two-finger rotation aren't reachable with a
/// single mouse pointer, so the desktop-native equivalents are used
/// instead: drag to reposition, mouse-wheel scroll to zoom, and a slider
/// for free-angle rotation (still fully continuous, just not gesture-driven).
class FrameCanvasEditor extends StatelessWidget {
  const FrameCanvasEditor({
    super.key,
    required this.frameConfig,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.onChanged,
  });

  final FrameConfig frameConfig;
  final int sourceWidth;
  final int sourceHeight;
  final ValueChanged<FrameConfig> onChanged;

  static const double _maxCanvasSize = 280;
  static const double _minScale = 0.2;
  static const double _maxScale = 8.0;

  @override
  Widget build(BuildContext context) {
    final target = frameConfig.targetSize;
    if (target == null) return const SizedBox.shrink();
    final (frameWidth, frameHeight) = target;
    final colorScheme = Theme.of(context).colorScheme;

    final frameAspect = frameWidth / frameHeight;
    final canvasWidth = frameAspect >= 1 ? _maxCanvasSize : _maxCanvasSize * frameAspect;
    final canvasHeight = frameAspect >= 1 ? _maxCanvasSize / frameAspect : _maxCanvasSize;
    final pixelsPerFrameUnit = canvasWidth / frameWidth;

    final placement = FramePlacementMath.compute(
      sourceWidth: sourceWidth,
      sourceHeight: sourceHeight,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      scale: frameConfig.scale,
      rotationDegrees: frameConfig.rotationDegrees,
      offsetXPercent: frameConfig.offsetXPercent,
      offsetYPercent: frameConfig.offsetYPercent,
    );

    // The *unrotated* video rectangle's on-screen size — rotating it here as
    // a widget-level transform, around its own center, produces the same
    // bounding box FFmpeg's rotate-then-scale filter chain does (see
    // FramePlacement.renderedScale's doc comment for why these commute).
    final videoOnScreenWidth = sourceWidth * placement.renderedScale * pixelsPerFrameUnit;
    final videoOnScreenHeight = sourceHeight * placement.renderedScale * pixelsPerFrameUnit;
    final centerX = frameConfig.offsetXPercent * canvasWidth;
    final centerY = frameConfig.offsetYPercent * canvasHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              final newScale = (frameConfig.scale - event.scrollDelta.dy * 0.001)
                  .clamp(_minScale, _maxScale);
              onChanged(frameConfig.copyWith(scale: newScale));
            }
          },
          child: GestureDetector(
            key: const Key('frameCanvasGestureDetector'),
            onPanUpdate: (details) {
              final newOffsetX =
                  (frameConfig.offsetXPercent + details.delta.dx / pixelsPerFrameUnit / frameWidth)
                      .clamp(-0.5, 1.5);
              final newOffsetY =
                  (frameConfig.offsetYPercent + details.delta.dy / pixelsPerFrameUnit / frameHeight)
                      .clamp(-0.5, 1.5);
              onChanged(frameConfig.copyWith(offsetXPercent: newOffsetX, offsetYPercent: newOffsetY));
            },
            child: Container(
              width: canvasWidth,
              height: canvasHeight,
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: centerX - videoOnScreenWidth / 2,
                    top: centerY - videoOnScreenHeight / 2,
                    width: videoOnScreenWidth,
                    height: videoOnScreenHeight,
                    child: Transform.rotate(
                      angle: frameConfig.rotationDegrees * math.pi / 180,
                      child: const ColoredBox(color: Colors.black),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Drag to move  •  Scroll to zoom (${(frameConfig.scale * 100).round()}%)',
          style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const SizedBox(width: 64, child: Text('Rotation')),
            Expanded(
              child: Slider(
                value: frameConfig.rotationDegrees,
                min: -180,
                max: 180,
                onChanged: (value) => onChanged(frameConfig.copyWith(rotationDegrees: value)),
              ),
            ),
            SizedBox(width: 40, child: Text('${frameConfig.rotationDegrees.round()}°')),
          ],
        ),
      ],
    );
  }
}
