import 'dart:io' show Directory;

import 'package:path/path.dart' as p;

import '../../domain/models/processing_job.dart';
import '../../domain/repositories/ffmpeg_runner.dart';
import '../../domain/repositories/storage_accessor.dart';
import 'ffmpeg_command_builder.dart';
import 'frame_filter_builder.dart';
import 'hardware_accel_detector.dart';
import 'part_label_filter_builder.dart';
import 'split_service.dart';
import 'watermark_filter_builder.dart';

/// Drives one [ProcessingJob] end to end: plans clips, runs FFmpeg for each,
/// and emits updated job snapshots as work progresses
/// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §6.3 — this state machine is
/// UI-independent by design, so a future mobile foreground service can
/// drive it headlessly without changes here).
///
/// One JobRunner instance processes one job at a time; [cancel] only makes
/// sense against a job currently in [run].
class JobRunner {
  JobRunner({
    required FFmpegRunner ffmpegRunner,
    required StorageAccessor storageAccessor,
    SplitService splitService = const SplitService(),
    WatermarkFilterBuilder watermarkFilterBuilder = const WatermarkFilterBuilder(),
    FrameFilterBuilder frameFilterBuilder = const FrameFilterBuilder(),
    PartLabelFilterBuilder partLabelFilterBuilder = const PartLabelFilterBuilder(),
    FFmpegCommandBuilder commandBuilder = const FFmpegCommandBuilder(),
    HardwareAccelDetector? hardwareAccelDetector,
  })  : _ffmpegRunner = ffmpegRunner,
        _storageAccessor = storageAccessor,
        _splitService = splitService,
        _watermarkFilterBuilder = watermarkFilterBuilder,
        _frameFilterBuilder = frameFilterBuilder,
        _partLabelFilterBuilder = partLabelFilterBuilder,
        _commandBuilder = commandBuilder,
        _hardwareAccelDetector = hardwareAccelDetector;

  final FFmpegRunner _ffmpegRunner;
  final StorageAccessor _storageAccessor;
  final SplitService _splitService;
  final WatermarkFilterBuilder _watermarkFilterBuilder;
  final FrameFilterBuilder _frameFilterBuilder;
  final PartLabelFilterBuilder _partLabelFilterBuilder;
  final FFmpegCommandBuilder _commandBuilder;
  /// Null in tests / when hardware detection isn't wired up — the command
  /// builder already defaults to libx264 (CPU) in that case.
  final HardwareAccelDetector? _hardwareAccelDetector;

  FFmpegProcess? _currentProcess;
  bool _cancelRequested = false;

  static const _maxRecentOutputLines = 20;

  /// Emits an updated [ProcessingJob] after each meaningful change: job
  /// start, per-clip progress and completion, and the final
  /// completed/cancelled/failed status. The stream closes once the job
  /// reaches a terminal status.
  Stream<ProcessingJob> run(ProcessingJob initialJob) async* {
    _cancelRequested = false;

    final clips = _splitService.planClips(
      source: initialJob.sourceFile,
      config: initialJob.splitConfig,
    );
    if (clips.isEmpty) {
      yield initialJob.copyWith(status: JobStatus.failed);
      return;
    }

    await _storageAccessor.ensureOutputDirectory(initialJob.outputFolder);

    var job = initialJob.copyWith(
      status: JobStatus.running,
      progress: JobProgress(totalClips: clips.length),
    );
    yield job;

    // The text watermark's text is read from a file rather than embedded as
    // a filter-string literal (see WatermarkFilterBuilder) — write it once
    // up front, shared by every clip's command, and clean it up once the
    // job reaches a terminal state regardless of how it got there.
    final watermarkTextContent = _watermarkFilterBuilder.textFileContent(initialJob.watermarkConfig);
    final watermarkTextPath = p.join(Directory.systemTemp.path, 'mediasplit_pro_watermark_${initialJob.id}.txt');
    if (watermarkTextContent != null) {
      await _storageAccessor.writeTextFile(watermarkTextPath, watermarkTextContent);
    }

    // Unlike the watermark's text, the part label's text file is rewritten
    // once *per clip* inside the loop below — "Part - 1", "Part - 2", ... —
    // since it must differ for every clip of the same job
    // (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md §5). The path itself, and the
    // filter string referencing it, are still only computed once.
    final partLabelPath = p.join(Directory.systemTemp.path, 'mediasplit_pro_partlabel_${initialJob.id}.txt');

    try {
      final watermarkPlan = _watermarkFilterBuilder.build(initialJob.watermarkConfig, textFilePath: watermarkTextPath);
      // Only built for a source that actually has a video stream — an
      // audio-only file has no frame to place into a canvas, regardless of
      // what FrameConfig.mode happens to be set to.
      final hasVideo = !initialJob.sourceFile.isAudioOnly;
      final framePlan = hasVideo
          ? _frameFilterBuilder.build(
              initialJob.frameConfig,
              sourceWidth: initialJob.sourceFile.width,
              sourceHeight: initialJob.sourceFile.height,
            )
          : null;
      // The part label's canvas is the frame stage's own output size when
      // active, or the source's own (untouched) size otherwise — either
      // way it needs a real video frame to draw onto, same as the frame
      // stage above.
      final (int, int)? labelCanvasSize = !hasVideo
          ? null
          : framePlan != null
              ? initialJob.frameConfig.targetSize!
              : (initialJob.sourceFile.width, initialJob.sourceFile.height);
      final partLabelFilter = labelCanvasSize == null
          ? null
          : _partLabelFilterBuilder.build(
              initialJob.partLabelConfig,
              textFilePath: partLabelPath,
              canvasWidth: labelCanvasSize.$1,
              canvasHeight: labelCanvasSize.$2,
            );
      // Only worth detecting when we're actually re-encoding; the stream-copy
      // fast path never touches an encoder (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §12).
      final videoEncoder = (watermarkPlan != null || framePlan != null || partLabelFilter != null) &&
              _hardwareAccelDetector != null
          ? await _hardwareAccelDetector.detectVideoEncoder()
          : 'libx264';
      final stopwatch = Stopwatch()..start();
      final completed = <String>[];
      final failed = <ClipFailure>[];

      for (final clip in clips) {
        if (_cancelRequested) break;

        if (partLabelFilter != null) {
          await _storageAccessor.writeTextFile(partLabelPath, _partLabelFilterBuilder.textFor(clip.index));
        }

        final outputPath = p.join(initialJob.outputFolder, clip.outputFileName);
        final args = _commandBuilder.buildSplitCommand(
          inputPath: initialJob.sourceFile.path,
          start: clip.start,
          duration: clip.duration,
          outputPath: outputPath,
          watermarkPlan: watermarkPlan,
          framePlan: framePlan,
          partLabelFilter: partLabelFilter,
          videoEncoder: videoEncoder,
        );

        final process = _ffmpegRunner.start(args);
        _currentProcess = process;

        var latestSpeed = job.progress.speedMultiplier;
        // Bounded tail of ffmpeg's combined stdout/stderr, so a failure reason
        // can show *why* ffmpeg exited (bad filter, unsupported codec, disk
        // full, ...) instead of just its exit code — the actual message is
        // always among the last few lines, however many `-progress` lines
        // preceded it.
        final recentOutput = <String>[];
        final subscription = process.output.listen((line) {
          recentOutput.add(line);
          if (recentOutput.length > _maxRecentOutputLines) recentOutput.removeAt(0);

          final speed = _parseSpeedField(line);
          if (speed != null) {
            latestSpeed = speed;
            job = job.copyWith(
              progress: JobProgress(
                currentClip: clip.index,
                totalClips: clips.length,
                overallPercent: _percentThroughClip(clip.index - 1, clips.length),
                speedMultiplier: latestSpeed,
                elapsed: stopwatch.elapsed,
                etaEstimate: _estimateEta(stopwatch.elapsed, clip.index - 1, clips.length),
              ),
            );
          }
        });

        final exitCode = await process.exitCode;
        await subscription.cancel();
        _currentProcess = null;

        if (_cancelRequested) {
          await _storageAccessor.deleteFile(outputPath);
          break;
        }

        if (exitCode == 0) {
          completed.add(outputPath);
        } else {
          failed.add(ClipFailure(outputPath: outputPath, reason: _describeFailure(exitCode, recentOutput)));
          await _storageAccessor.deleteFile(outputPath);
        }

        job = job.copyWith(
          completedFiles: List.of(completed),
          failedFiles: List.of(failed),
          progress: JobProgress(
            currentClip: clip.index,
            totalClips: clips.length,
            overallPercent: _percentThroughClip(clip.index, clips.length),
            speedMultiplier: latestSpeed,
            elapsed: stopwatch.elapsed,
            etaEstimate: _estimateEta(stopwatch.elapsed, clip.index, clips.length),
          ),
        );
        yield job;
      }

      stopwatch.stop();
      job = job.copyWith(status: _cancelRequested ? JobStatus.cancelled : JobStatus.completed);
      yield job;
    } finally {
      if (watermarkTextContent != null) {
        await _storageAccessor.deleteFile(watermarkTextPath);
      }
      if (initialJob.partLabelConfig.enabled) {
        await _storageAccessor.deleteFile(partLabelPath);
      }
    }
  }

  /// Kills the in-flight FFmpeg process (if any) and stops the job after
  /// the current clip is torn down — the partial output for that clip is
  /// deleted so it's never mistaken for a completed one (original PRD §24).
  void cancel() {
    _cancelRequested = true;
    _currentProcess?.cancel();
  }

  double _percentThroughClip(int clipsFullyDone, int totalClips) =>
      (clipsFullyDone / totalClips * 100).clamp(0, 100);

  Duration? _estimateEta(Duration elapsed, int clipsDone, int totalClips) {
    if (clipsDone == 0) return null;
    final perClipMicros = elapsed.inMicroseconds / clipsDone;
    final remaining = totalClips - clipsDone;
    return Duration(microseconds: (perClipMicros * remaining).round());
  }

  /// Builds a diagnosable failure reason from whatever ffmpeg actually
  /// printed, falling back to the bare exit code if nothing was captured
  /// (e.g. the process was killed before producing any output).
  String _describeFailure(int exitCode, List<String> recentOutput) {
    final relevant = recentOutput.map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (relevant.isEmpty) {
      return 'ffmpeg exited with code $exitCode';
    }
    return 'ffmpeg exited with code $exitCode: ${relevant.join(' | ')}';
  }

  /// ffmpeg's `-progress pipe:1` output is `key=value` lines; `speed=2.81x`
  /// is the one this app surfaces (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §7).
  double? _parseSpeedField(String line) {
    if (!line.startsWith('speed=')) return null;
    final raw = line.substring('speed='.length).trim();
    return double.tryParse(raw.replaceAll('x', ''));
  }
}
