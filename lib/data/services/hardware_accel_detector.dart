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

  /// Returns the first hardware encoder that actually completes a real
  /// encode, or 'libx264' if none do. `ffmpeg -encoders` only reports what
  /// the binary was *compiled* with — a prebuilt ffmpeg.exe typically lists
  /// all three regardless of which GPU (if any) is actually present, so
  /// checking that list alone can pick an encoder that then fails on every
  /// clip for the whole session. A throwaway 1-frame encode is the only way
  /// to confirm the hardware/driver path genuinely initializes. Result is
  /// cached for the lifetime of this instance — encoder availability
  /// doesn't change mid-session.
  Future<String> detectVideoEncoder() async {
    final cached = _cached;
    if (cached != null) return cached;

    var resolved = 'libx264';
    for (final encoder in _knownEncoders) {
      if (await _canActuallyEncode(encoder)) {
        resolved = encoder;
        break;
      }
    }

    _cached = resolved;
    return resolved;
  }

  /// Runs one real, tiny encode with [encoder] and reports whether it
  /// succeeded — the only reliable signal that the hardware/driver path
  /// actually works, as opposed to merely being compiled into this ffmpeg
  /// build.
  Future<bool> _canActuallyEncode(String encoder) async {
    try {
      final result = await Process.run(locator.ffmpegPath, [
        '-hide_banner',
        '-loglevel', 'error',
        '-f', 'lavfi',
        '-i', 'color=c=black:s=64x64:d=0.1',
        '-frames:v', '1',
        '-c:v', encoder,
        '-f', 'null',
        '-',
      ]);
      return result.exitCode == 0;
    } catch (_) {
      // Binary missing/unreadable — treat as unusable, fall through to CPU.
      return false;
    }
  }
}
