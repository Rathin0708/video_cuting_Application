import 'dart:io';

import 'package:path/path.dart' as p;

/// Resolves the bundled FFmpeg/FFprobe binaries relative to the running
/// executable's install directory — never a hardcoded machine path
/// (original PRD Rule 16/17; docs/MEDIASPLIT_PRO_MASTER_SPEC.md §11.1).
class FFmpegBinaryLocator {
  /// [installDirOverride] exists only so tests can point this at a fixture
  /// directory instead of the real executable's location.
  const FFmpegBinaryLocator({String? installDirOverride})
      : _installDirOverride = installDirOverride;

  final String? _installDirOverride;

  String get ffmpegPath => _resolve('ffmpeg.exe');
  String get ffprobePath => _resolve('ffprobe.exe');

  String _resolve(String binaryName) {
    final installDir = _installDirOverride ?? p.dirname(Platform.resolvedExecutable);
    return p.join(installDir, binaryName);
  }

  bool get binariesPresent =>
      File(ffmpegPath).existsSync() && File(ffprobePath).existsSync();
}
