import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/core/platform/ffmpeg_binary_locator.dart';

void main() {
  group('FFmpegBinaryLocator', () {
    test('resolves binaries next to the install directory, never a hardcoded path', () {
      const locator = FFmpegBinaryLocator(installDirOverride: r'C:\Program Files\MediaSplit Pro');

      expect(locator.ffmpegPath, r'C:\Program Files\MediaSplit Pro\ffmpeg.exe');
      expect(locator.ffprobePath, r'C:\Program Files\MediaSplit Pro\ffprobe.exe');
    });

    test('binariesPresent is false when the binaries do not exist at the resolved path', () {
      const locator = FFmpegBinaryLocator(installDirOverride: r'C:\nonexistent\path\for\tests');
      expect(locator.binariesPresent, isFalse);
    });
  });
}
