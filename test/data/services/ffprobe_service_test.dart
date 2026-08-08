import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/core/errors.dart';
import 'package:mediasplit_pro/data/services/ffprobe_service.dart';
import 'package:mediasplit_pro/domain/repositories/ffprobe_runner.dart';

void main() {
  const service = FFprobeService(_UnusedRunner());

  test('parses a video+audio mp4 probe result into a MediaFile', () {
    const rawJson = '''
    {
      "streams": [
        {"codec_type": "video", "codec_name": "h264", "width": 1920, "height": 1080, "r_frame_rate": "30000/1001", "bit_rate": "4500000"},
        {"codec_type": "audio", "codec_name": "aac"}
      ],
      "format": {"filename": "Lecture.mp4", "duration": "7200.000000", "size": "5173452800", "bit_rate": "5748280"}
    }
    ''';

    final media = service.parseProbeJson(r'C:\videos\Lecture.mp4', rawJson);

    expect(media.name, 'Lecture.mp4');
    expect(media.duration, const Duration(hours: 2));
    expect(media.width, 1920);
    expect(media.height, 1080);
    expect(media.videoCodec, 'h264');
    expect(media.audioCodec, 'aac');
    expect(media.frameRate, closeTo(29.97, 0.01));
    expect(media.sizeBytes, 5173452800);
    expect(media.bitrateBps, 5748280);
    expect(media.isAudioOnly, isFalse);
  });

  test('parses an audio-only mp3 probe result with no video stream', () {
    const rawJson = '''
    {
      "streams": [{"codec_type": "audio", "codec_name": "mp3"}],
      "format": {"filename": "podcast.mp3", "duration": "1800.5", "size": "28800000", "bit_rate": "128000"}
    }
    ''';

    final media = service.parseProbeJson(r'C:\audio\podcast.mp3', rawJson);

    expect(media.isAudioOnly, isTrue);
    expect(media.width, 0);
    expect(media.height, 0);
    expect(media.videoCodec, isNull);
    expect(media.audioCodec, 'mp3');
    expect(media.frameRate, 0);
    expect(media.duration, const Duration(seconds: 1800, milliseconds: 500));
  });

  test('throws FFprobeException on malformed JSON instead of crashing', () {
    expect(
      () => service.parseProbeJson(r'C:\videos\broken.mp4', 'not json'),
      throwsA(isA<FFprobeException>()),
    );
  });

  test('throws FFprobeException when the "format" section is missing', () {
    expect(
      () => service.parseProbeJson(r'C:\videos\weird.mp4', '{"streams": []}'),
      throwsA(isA<FFprobeException>()),
    );
  });
}

/// parseProbeJson doesn't call the runner, so this stands in for a
/// FFprobeService constructed with a runner that's never invoked in these tests.
class _UnusedRunner implements FFprobeRunner {
  const _UnusedRunner();
  @override
  Future<String> probeJson(String filePath) => throw UnimplementedError();
}
