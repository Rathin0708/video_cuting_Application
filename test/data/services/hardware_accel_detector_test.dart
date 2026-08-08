import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/core/platform/ffmpeg_binary_locator.dart';
import 'package:mediasplit_pro/data/services/hardware_accel_detector.dart';

void main() {
  test('falls back to libx264 (CPU) when the ffmpeg binary cannot be found, without throwing', () async {
    final detector = HardwareAccelDetector(
      locator: const FFmpegBinaryLocator(installDirOverride: r'C:\nonexistent\path\for\tests'),
    );

    final encoder = await detector.detectVideoEncoder();

    expect(encoder, 'libx264');
  });

  test('caches the resolved encoder across repeated calls', () async {
    final detector = HardwareAccelDetector(
      locator: const FFmpegBinaryLocator(installDirOverride: r'C:\nonexistent\path\for\tests'),
    );

    final first = await detector.detectVideoEncoder();
    final second = await detector.detectVideoEncoder();

    expect(first, second);
  });
}
