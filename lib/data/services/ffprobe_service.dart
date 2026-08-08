import 'dart:convert';

import '../../core/errors.dart';
import '../../domain/models/media_file.dart';
import '../../domain/repositories/ffprobe_runner.dart';

/// Extracts media metadata via FFprobe and parses its JSON output into a
/// [MediaFile] (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §7). JSON parsing is kept
/// separate from [FFprobeRunner] so it's unit-testable against canned output
/// without invoking the real ffprobe.exe.
class FFprobeService {
  const FFprobeService(this._runner);

  final FFprobeRunner _runner;

  Future<MediaFile> analyze(String path) async {
    final rawJson = await _runner.probeJson(path);
    return parseProbeJson(path, rawJson);
  }

  MediaFile parseProbeJson(String path, String rawJson) {
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(rawJson) as Map<String, dynamic>;
    } on FormatException catch (e) {
      throw FFprobeException('Could not parse ffprobe output for $path: $e');
    }

    final format = data['format'] as Map<String, dynamic>?;
    if (format == null) {
      throw FFprobeException('ffprobe output missing "format" section for $path');
    }

    final streams = (data['streams'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final videoStream = _firstOfType(streams, 'video');
    final audioStream = _firstOfType(streams, 'audio');

    final durationSeconds = double.tryParse('${format['duration']}') ?? 0;
    final sizeBytes = int.tryParse('${format['size']}') ?? 0;
    final bitrateBps = int.tryParse('${format['bit_rate']}') ?? 0;
    final name = path.split(RegExp(r'[\\/]')).last;

    return MediaFile(
      path: path,
      name: name,
      sizeBytes: sizeBytes,
      duration: Duration(microseconds: (durationSeconds * Duration.microsecondsPerSecond).round()),
      width: (videoStream?['width'] as num?)?.toInt() ?? 0,
      height: (videoStream?['height'] as num?)?.toInt() ?? 0,
      videoCodec: videoStream?['codec_name'] as String?,
      audioCodec: audioStream?['codec_name'] as String?,
      frameRate: videoStream != null ? _parseFrameRate(videoStream['r_frame_rate'] as String?) : 0,
      bitrateBps: bitrateBps,
    );
  }

  Map<String, dynamic>? _firstOfType(List<Map<String, dynamic>> streams, String codecType) {
    for (final stream in streams) {
      if (stream['codec_type'] == codecType) return stream;
    }
    return null;
  }

  /// ffprobe reports frame rate as a rational string, e.g. "30000/1001".
  double _parseFrameRate(String? rFrameRate) {
    if (rFrameRate == null) return 0;
    final parts = rFrameRate.split('/');
    if (parts.length != 2) return double.tryParse(rFrameRate) ?? 0;
    final numerator = double.tryParse(parts[0]) ?? 0;
    final denominator = double.tryParse(parts[1]) ?? 1;
    if (denominator == 0) return 0;
    return numerator / denominator;
  }
}
