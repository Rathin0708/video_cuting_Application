import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/frame_placement_math.dart';
import '../../domain/models/frame_config.dart';
import '../../domain/models/part_label_config.dart';

/// Visual placement editor for Phase 2/3 of
/// docs/WATERMARK_FRAME_PLACEMENT_PLAN.md — an outer box for the target
/// frame and an inner black box for the source video's real aspect ratio,
/// positioned/scaled/rotated exactly as [FramePlacementMath] (shared with
/// [FrameFilterBuilder]) computes it, plus (when enabled) a draggable
/// "Part - 1" preview for the auto part-number label — what's drawn here can
/// never drift from what FFmpeg actually renders.
///
/// [frameWidth]/[frameHeight] are supplied by the caller rather than derived
/// from `frameConfig.targetSize` internally: the part label needs a canvas
/// to be positioned on even when frame customization itself is off
/// (`FrameConfig.mode == original`), in which case the caller passes the
/// source's own dimensions as the "frame".
///
/// This is a mouse/keyboard desktop app, not a touchscreen — true
/// simultaneous pinch-zoom and two-finger rotation aren't reachable with a
/// single mouse pointer, so the desktop-native equivalents are used
/// instead: drag to reposition, mouse-wheel scroll to zoom, and a slider
/// for free-angle rotation (still fully continuous, just not gesture-driven).
class FrameCanvasEditor extends StatefulWidget {
  const FrameCanvasEditor({
    super.key,
    required this.frameConfig,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.frameWidth,
    required this.frameHeight,
    required this.onChanged,
    required this.partLabelConfig,
    required this.onPartLabelChanged,
  });

  final FrameConfig frameConfig;
  final int sourceWidth;
  final int sourceHeight;
  final int frameWidth;
  final int frameHeight;
  final ValueChanged<FrameConfig> onChanged;
  final PartLabelConfig partLabelConfig;
  final ValueChanged<PartLabelConfig> onPartLabelChanged;

  @override
  State<FrameCanvasEditor> createState() => _FrameCanvasEditorState();
}

enum _DragTarget { video, label }

class _FrameCanvasEditorState extends State<FrameCanvasEditor> {
  static const double _maxCanvasSize = 280;
  static const double _minScale = 0.2;
  static const double _maxScale = 8.0;

  /// How close (in on-screen pixels) a drag must start to the label's
  /// current position to move the label instead of the video — the video
  /// box and label preview share a single GestureDetector (see class doc)
  /// rather than nesting two, since two overlapping pan recognizers would
  /// otherwise compete in Flutter's gesture arena and the outer one could
  /// silently swallow drags meant for the inner one.
  static const double _labelHitRadius = 28;

  /// Which element `onPanStart` decided this drag is for — decided once per
  /// gesture and reused by every subsequent `onPanUpdate` in that gesture.
  _DragTarget _dragTarget = _DragTarget.video;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final frameConfig = widget.frameConfig;
    final partLabelConfig = widget.partLabelConfig;
    final frameWidth = widget.frameWidth;
    final frameHeight = widget.frameHeight;

    final frameAspect = frameWidth / frameHeight;
    final canvasWidth = frameAspect >= 1 ? _maxCanvasSize : _maxCanvasSize * frameAspect;
    final canvasHeight = frameAspect >= 1 ? _maxCanvasSize / frameAspect : _maxCanvasSize;

    final placement = FramePlacementMath.compute(
      sourceWidth: widget.sourceWidth,
      sourceHeight: widget.sourceHeight,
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
    final pixelsPerFrameUnit = canvasWidth / frameWidth;
    final videoOnScreenWidth = widget.sourceWidth * placement.renderedScale * pixelsPerFrameUnit;
    final videoOnScreenHeight = widget.sourceHeight * placement.renderedScale * pixelsPerFrameUnit;
    final centerX = frameConfig.offsetXPercent * canvasWidth;
    final centerY = frameConfig.offsetYPercent * canvasHeight;
    final labelX = partLabelConfig.xPercent * canvasWidth;
    final labelY = partLabelConfig.yPercent * canvasHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              final newScale = (frameConfig.scale - event.scrollDelta.dy * 0.001)
                  .clamp(_minScale, _maxScale);
              widget.onChanged(frameConfig.copyWith(scale: newScale));
            }
          },
          child: GestureDetector(
            key: const Key('frameCanvasGestureDetector'),
            onPanStart: (details) {
              final distanceToLabel = (details.localPosition - Offset(labelX, labelY)).distance;
              _dragTarget = (partLabelConfig.enabled && distanceToLabel <= _labelHitRadius)
                  ? _DragTarget.label
                  : _DragTarget.video;
            },
            onPanUpdate: (details) {
              if (_dragTarget == _DragTarget.label) {
                final newX = (partLabelConfig.xPercent + details.delta.dx / canvasWidth).clamp(0.0, 1.0);
                final newY = (partLabelConfig.yPercent + details.delta.dy / canvasHeight).clamp(0.0, 1.0);
                widget.onPartLabelChanged(partLabelConfig.copyWith(xPercent: newX, yPercent: newY));
              } else {
                final newOffsetX =
                    (frameConfig.offsetXPercent + details.delta.dx / canvasWidth).clamp(-0.5, 1.5);
                final newOffsetY =
                    (frameConfig.offsetYPercent + details.delta.dy / canvasHeight).clamp(-0.5, 1.5);
                widget.onChanged(frameConfig.copyWith(offsetXPercent: newOffsetX, offsetYPercent: newOffsetY));
              }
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
                  if (partLabelConfig.enabled)
                    Positioned.fill(
                      // Alignment ranges -1.0 (edge) .. 1.0 (far edge), 0.0
                      // center — converting the 0.0..1.0 xPercent/yPercent
                      // convention this way means the label is always
                      // exactly centered on its own anchor point without
                      // this widget ever needing to measure the text's size.
                      // Purely presentational (no gesture of its own — see
                      // the single shared GestureDetector above).
                      child: IgnorePointer(
                        child: Align(
                          alignment: Alignment(
                            partLabelConfig.xPercent * 2 - 1,
                            partLabelConfig.yPercent * 2 - 1,
                          ),
                          child: Text(
                            'Part - 1',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: partLabelConfig.opacity),
                              fontSize: (partLabelConfig.fontSize / frameHeight * canvasHeight).clamp(10, 28),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          partLabelConfig.enabled
              ? 'Drag to move  •  Scroll to zoom (${(frameConfig.scale * 100).round()}%)  •  drag near "Part - 1" to move the label'
              : 'Drag to move  •  Scroll to zoom (${(frameConfig.scale * 100).round()}%)',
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
                onChanged: (value) => widget.onChanged(frameConfig.copyWith(rotationDegrees: value)),
              ),
            ),
            SizedBox(width: 40, child: Text('${frameConfig.rotationDegrees.round()}°')),
          ],
        ),
      ],
    );
  }
}
