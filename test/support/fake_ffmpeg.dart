import 'dart:async';

import 'package:mediasplit_pro/domain/models/frame_config.dart';
import 'package:mediasplit_pro/domain/models/media_file.dart';
import 'package:mediasplit_pro/domain/models/part_label_config.dart';
import 'package:mediasplit_pro/domain/models/processing_job.dart';
import 'package:mediasplit_pro/domain/models/split_config.dart';
import 'package:mediasplit_pro/domain/models/watermark_config.dart';
import 'package:mediasplit_pro/domain/repositories/ffmpeg_runner.dart';
import 'package:mediasplit_pro/domain/repositories/ffprobe_runner.dart';
import 'package:mediasplit_pro/domain/repositories/storage_accessor.dart';

/// Shared test doubles for JobRunner/BatchRunner tests — a scriptable fake
/// FFmpeg process the test drives by hand (emit progress lines, complete
/// with an exit code) instead of running the real ffmpeg.exe.
class ControllableProcess implements FFmpegProcess {
  final _outputController = StreamController<String>.broadcast();
  final Completer<int> _exitCompleter = Completer<int>();
  bool cancelCalled = false;

  @override
  Stream<String> get output => _outputController.stream;

  @override
  Future<int> get exitCode => _exitCompleter.future;

  @override
  void cancel() => cancelCalled = true;

  void emitLine(String line) => _outputController.add(line);

  void complete(int code) {
    if (!_exitCompleter.isCompleted) _exitCompleter.complete(code);
    _outputController.close();
  }
}

class FakeFFmpegRunner implements FFmpegRunner {
  final List<ControllableProcess> processes = [];
  final List<List<String>> startedArgs = [];

  @override
  FFmpegProcess start(List<String> args) {
    startedArgs.add(args);
    final process = ControllableProcess();
    processes.add(process);
    return process;
  }
}

class FakeStorageAccessor implements StorageAccessor {
  FakeStorageAccessor({
    this.availableBytes = 1 << 40,
    Set<String>? preexistingPaths,
  }) : _remainingExistingPaths = {...?preexistingPaths};

  /// What [availableDiskSpaceBytes] reports for any path.
  int availableBytes;

  /// Paths that report true from [pathExists] exactly once each — set up a
  /// "this folder is already taken" scenario, e.g. for collision-resolution
  /// tests. Each entry is consumed after being checked once, so a retry with
  /// a suffixed name reports false (not taken).
  final Set<String> _remainingExistingPaths;

  final List<String> deletedPaths = [];
  final List<String> ensuredDirs = [];

  /// Path -> content of the *most recent* [writeTextFile] call to that
  /// path, e.g. for asserting the watermark text-file fixture was written
  /// with the right content.
  final Map<String, String> writtenTextFiles = {};

  /// Every [writeTextFile] call, in order — unlike [writtenTextFiles] (which
  /// only keeps the latest value per path), this captures the full sequence
  /// of writes to the same path, e.g. for asserting the part label's
  /// per-clip file is rewritten "Part - 1", "Part - 2", ... in order.
  final List<MapEntry<String, String>> textFileWriteHistory = [];

  @override
  Future<String> ensureOutputDirectory(String requestedPath) async {
    ensuredDirs.add(requestedPath);
    return requestedPath;
  }

  @override
  Future<void> deleteFile(String path) async => deletedPaths.add(path);

  @override
  Future<int> availableDiskSpaceBytes(String path) async => availableBytes;

  @override
  Future<bool> pathExists(String path) async => _remainingExistingPaths.remove(path);

  @override
  Future<String> resolveInputPath(String source) async => source;

  @override
  Future<void> writeTextFile(String path, String content) async {
    writtenTextFiles[path] = content;
    textFileWriteHistory.add(MapEntry(path, content));
  }
}

/// Returns canned ffprobe JSON per path, or throws if the path wasn't
/// registered — mirrors the shape FFprobeService.parseProbeJson expects.
class FakeFFprobeRunner implements FFprobeRunner {
  FakeFFprobeRunner(this.jsonByPath);
  final Map<String, String> jsonByPath;

  @override
  Future<String> probeJson(String filePath) async {
    final json = jsonByPath[filePath];
    if (json == null) {
      throw StateError('FakeFFprobeRunner has no canned response for $filePath');
    }
    return json;
  }
}

String sampleProbeJson({required int durationSeconds, int sizeBytes = 1000}) => '''
{
  "streams": [
    {"codec_type": "video", "codec_name": "h264", "width": 1920, "height": 1080, "r_frame_rate": "30/1", "bit_rate": "4500000"},
    {"codec_type": "audio", "codec_name": "aac"}
  ],
  "format": {"duration": "$durationSeconds.000000", "size": "$sizeBytes", "bit_rate": "5000000"}
}
''';

ProcessingJob buildTestJob({
  required int durationSeconds,
  required int splitSeconds,
  String name = 'Lecture.mp4',
  String id = 'job-1',
  WatermarkConfig watermarkConfig = const WatermarkConfig(enabled: false),
  FrameConfig frameConfig = const FrameConfig(),
  PartLabelConfig partLabelConfig = const PartLabelConfig(),
}) {
  return ProcessingJob(
    id: id,
    sourceFile: MediaFile(
      path: 'C:\\videos\\$name',
      name: name,
      sizeBytes: 1000,
      duration: Duration(seconds: durationSeconds),
      width: 1920,
      height: 1080,
      videoCodec: 'h264',
      audioCodec: 'aac',
      frameRate: 30,
      bitrateBps: 5000000,
    ),
    outputFolder: 'C:\\out\\${name}_2026-08-08',
    splitConfig: SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: splitSeconds)),
    watermarkConfig: watermarkConfig,
    frameConfig: frameConfig,
    partLabelConfig: partLabelConfig,
  );
}

Future<void> flushMicrotasks() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
