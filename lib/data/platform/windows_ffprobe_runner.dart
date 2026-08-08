import 'dart:io';

import '../../core/errors.dart';
import '../../core/platform/ffmpeg_binary_locator.dart';
import '../../domain/repositories/ffprobe_runner.dart';

class WindowsFFprobeRunner implements FFprobeRunner {
  WindowsFFprobeRunner({this.locator = const FFmpegBinaryLocator()});

  final FFmpegBinaryLocator locator;

  @override
  Future<String> probeJson(String filePath) async {
    final result = await Process.run(locator.ffprobePath, [
      '-v', 'quiet',
      '-print_format', 'json',
      '-show_format',
      '-show_streams',
      filePath,
    ]);

    if (result.exitCode != 0) {
      final stderr = (result.stderr as String).trim();
      throw FFprobeException(
        stderr.isEmpty ? 'ffprobe exited with code ${result.exitCode}' : stderr,
      );
    }
    return result.stdout as String;
  }
}
