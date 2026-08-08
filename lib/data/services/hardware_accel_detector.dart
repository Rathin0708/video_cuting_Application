import 'dart:io';

import '../../core/platform/ffmpeg_binary_locator.dart';

/// Detects available hardware H.264 encoders so watermark re-encoding can
/// use them instead of CPU-only libx264 (original PRD §30; docs/
/// MEDIASPLIT_PRO_MASTER_SPEC.md §4.5). Hardware acceleration is always an
/// optimization with a mandatory CPU fallback — this never throws; any
/// detection failure just means libx264.
class HardwareAccelDetector {
  HardwareAccelDetector({this.locator = const FFmpegBinaryLocator()});

  final FFmpegBinaryLocator locator;

  static const _knownEncoders = [
    'h264_nvenc', // NVIDIA
    'h264_qsv', // Intel Quick Sync
    'h264_amf', // AMD
  ];

  String? _cached;

  /// Returns the first available hardware encoder, or 'libx264' if none are
  /// usable. Result is cached for the lifetime of this instance — encoder
  /// availability doesn't change mid-session.
  Future<String> detectVideoEncoder() async {
    final cached = _cached;
    if (cached != null) return cached;

    var resolved = 'libx264';
    try {
      final result = await Process.run(locator.ffmpegPath, ['-hide_banner', '-encoders']);
      if (result.exitCode == 0) {
        final output = result.stdout as String;
        for (final encoder in _knownEncoders) {
          if (output.contains(encoder)) {
            resolved = encoder;
            break;
          }
        }
      }
    } catch (_) {
      // Binary missing/unreadable — fall through to CPU.
    }

    _cached = resolved;
    return resolved;
  }
}
