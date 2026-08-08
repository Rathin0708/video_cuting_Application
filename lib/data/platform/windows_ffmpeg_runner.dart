import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/platform/ffmpeg_binary_locator.dart';
import '../../domain/repositories/ffmpeg_runner.dart';

class WindowsFFmpegRunner implements FFmpegRunner {
  WindowsFFmpegRunner({this.locator = const FFmpegBinaryLocator()});

  final FFmpegBinaryLocator locator;

  @override
  FFmpegProcess start(List<String> args) {
    return _WindowsFFmpegProcess(locator.ffmpegPath, args);
  }
}

class _WindowsFFmpegProcess implements FFmpegProcess {
  _WindowsFFmpegProcess(String executable, List<String> args) {
    _exitCodeFuture = _run(executable, args);
  }

  final _outputController = StreamController<String>.broadcast();
  Process? _process;
  late final Future<int> _exitCodeFuture;

  Future<int> _run(String executable, List<String> args) async {
    final process = await Process.start(executable, args);
    _process = process;

    final stdoutDone = process.stdout
        .transform(const SystemEncoding().decoder)
        .transform(const LineSplitter())
        .listen(_outputController.add)
        .asFuture<void>();
    final stderrDone = process.stderr
        .transform(const SystemEncoding().decoder)
        .transform(const LineSplitter())
        .listen(_outputController.add)
        .asFuture<void>();

    final code = await process.exitCode;
    await Future.wait([stdoutDone, stderrDone]);
    unawaited(_outputController.close());
    return code;
  }

  @override
  Stream<String> get output => _outputController.stream;

  @override
  Future<int> get exitCode => _exitCodeFuture;

  @override
  void cancel() {
    _process?.kill(ProcessSignal.sigterm);
  }
}
