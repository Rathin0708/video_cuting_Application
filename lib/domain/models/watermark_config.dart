import 'package:equatable/equatable.dart';

enum WatermarkType { image, text }

enum WatermarkPosition {
  topLeft,
  topCenter,
  topRight,
  centerLeft,
  center,
  centerRight,
  bottomLeft,
  bottomCenter,
  bottomRight,
}

class WatermarkConfig extends Equatable {
  const WatermarkConfig({
    this.enabled = false,
    this.type = WatermarkType.text,
    this.imagePath,
    this.text,
    this.fontSize = 24,
    this.position = WatermarkPosition.bottomRight,
    this.opacity = 0.7,
    this.scalePercent = 15,
    this.marginPx = 24,
  });

  final bool enabled;
  final WatermarkType type;

  /// Required when [type] is [WatermarkType.image] and [enabled] is true.
  final String? imagePath;

  /// Required when [type] is [WatermarkType.text] and [enabled] is true.
  final String? text;
  final double fontSize;

  final WatermarkPosition position;

  /// 0.0 (fully transparent) to 1.0 (fully opaque).
  final double opacity;

  /// Watermark size as a percentage of the source frame width; aspect ratio is preserved.
  final double scalePercent;
  final double marginPx;

  WatermarkConfig copyWith({
    bool? enabled,
    WatermarkType? type,
    String? imagePath,
    String? text,
    double? fontSize,
    WatermarkPosition? position,
    double? opacity,
    double? scalePercent,
    double? marginPx,
  }) {
    return WatermarkConfig(
      enabled: enabled ?? this.enabled,
      type: type ?? this.type,
      imagePath: imagePath ?? this.imagePath,
      text: text ?? this.text,
      fontSize: fontSize ?? this.fontSize,
      position: position ?? this.position,
      opacity: opacity ?? this.opacity,
      scalePercent: scalePercent ?? this.scalePercent,
      marginPx: marginPx ?? this.marginPx,
    );
  }

  @override
  List<Object?> get props => [
        enabled,
        type,
        imagePath,
        text,
        fontSize,
        position,
        opacity,
        scalePercent,
        marginPx,
      ];
}
