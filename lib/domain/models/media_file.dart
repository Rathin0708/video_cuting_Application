import 'package:equatable/equatable.dart';

class MediaFile extends Equatable {
  const MediaFile({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.duration,
    required this.width,
    required this.height,
    required this.videoCodec,
    required this.audioCodec,
    required this.frameRate,
    required this.bitrateBps,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final Duration duration;

  /// 0 for audio-only files.
  final int width;
  final int height;

  /// Null for audio-only files.
  final String? videoCodec;
  final String? audioCodec;

  /// 0 for audio-only files.
  final double frameRate;
  final int bitrateBps;

  bool get isAudioOnly => videoCodec == null;

  @override
  List<Object?> get props => [
        path,
        name,
        sizeBytes,
        duration,
        width,
        height,
        videoCodec,
        audioCodec,
        frameRate,
        bitrateBps,
      ];
}
