import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

import '../../core/errors.dart';
import '../../core/format_utils.dart';
import '../../data/services/batch_runner.dart';
import '../../data/services/ffprobe_service.dart';
import '../../data/services/job_runner.dart';
import '../../domain/models/frame_config.dart';
import '../../domain/models/media_file.dart';
import '../../domain/models/part_label_config.dart';
import '../../domain/models/processing_job.dart';
import '../../domain/models/split_config.dart';
import '../../domain/models/watermark_config.dart';
import '../../domain/repositories/storage_accessor.dart';
import 'wizard_state.dart';

/// Orchestrates the wizard's UI state, triggers media analysis (Phase 4) on
/// file selection, and owns the active job(s)' lifecycle via [JobRunner]
/// (single file) or [BatchRunner] (multiple files, Phase 12 — sequential,
/// never concurrent FFmpeg processes, original PRD §28). The job state
/// machine itself lives in JobRunner/BatchRunner, independent of this Cubit
/// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §6.3) — this Cubit only forwards
/// their stream into UI state.
class WizardCubit extends Cubit<WizardState> {
  WizardCubit({
    required FFprobeService ffprobeService,
    required JobRunner jobRunner,
    required BatchRunner batchRunner,
    required StorageAccessor storageAccessor,
  })  : _ffprobeService = ffprobeService,
        _jobRunner = jobRunner,
        _batchRunner = batchRunner,
        _storageAccessor = storageAccessor,
        super(const WizardState());

  final FFprobeService _ffprobeService;
  final JobRunner _jobRunner;
  final BatchRunner _batchRunner;
  final StorageAccessor _storageAccessor;
  StreamSubscription<ProcessingJob>? _jobSubscription;

  /// [additionalPaths] holds any extra files picked alongside [path] on the
  /// Home screen (original PRD §28) — only [path] is analyzed/previewed
  /// immediately; the rest are analyzed lazily in [startProcessing].
  Future<void> selectFile(String path, int sizeBytes, {List<String> additionalPaths = const []}) async {
    emit(state.copyWith(
      selectedFilePath: path,
      selectedFileSizeBytes: sizeBytes,
      additionalFilePaths: additionalPaths,
      clearMediaFile: true,
      clearMediaAnalysisError: true,
    ));

    try {
      final media = await _ffprobeService.analyze(path);
      if (state.selectedFilePath != path) return; // user picked a different file meanwhile
      emit(state.copyWith(mediaFile: media));
    } on FFprobeException catch (e) {
      if (state.selectedFilePath != path) return;
      debugPrint('FFprobe analysis failed for $path: $e');
      emit(state.copyWith(mediaAnalysisError: 'Unable to read this media file.'));
    }
  }

  void setSplitMethod(SplitMethod method) {
    final current = state.splitConfig;
    emit(state.copyWith(
      splitConfig: SplitConfig(
        method: method,
        duration: method == SplitMethod.byDuration
            ? (current.duration ?? const Duration(seconds: 20))
            : null,
        numberOfParts: method == SplitMethod.byParts
            ? (current.numberOfParts ?? 10)
            : null,
        namingMode: current.namingMode,
      ),
    ));
  }

  void setSplitDuration(Duration duration) {
    emit(state.copyWith(
      splitConfig: SplitConfig(
        method: SplitMethod.byDuration,
        duration: duration,
        namingMode: state.splitConfig.namingMode,
      ),
    ));
  }

  void setSplitParts(int parts) {
    emit(state.copyWith(
      splitConfig: SplitConfig(
        method: SplitMethod.byParts,
        numberOfParts: parts,
        namingMode: state.splitConfig.namingMode,
      ),
    ));
  }

  void setWatermarkConfig(WatermarkConfig config) {
    emit(state.copyWith(watermarkConfig: config));
  }

  void setFrameConfig(FrameConfig config) {
    emit(state.copyWith(frameConfig: config));
  }

  void setPartLabelConfig(PartLabelConfig config) {
    emit(state.copyWith(partLabelConfig: config));
  }

  void setOutputFolder(String folder) {
    emit(state.copyWith(outputFolder: folder));
  }

  /// Starts processing the selected file(s). Requires the primary file's
  /// media analysis to have already succeeded (a real duration is required
  /// to plan clips) and an output folder to be chosen. Creates a dedicated
  /// per-job subfolder under the chosen folder for each file (original PRD
  /// §22), e.g. `<folder>/Lecture_2026-08-08/`, auto-suffixed if that folder
  /// already exists so a rerun never silently overwrites previous output.
  /// Blocks (rather than just warning) when available disk space looks
  /// insufficient for the whole batch (original PRD §31) — returns false
  /// without starting in that case.
  Future<bool> startProcessing() async {
    final primaryMedia = state.mediaFile;
    final baseFolder = state.outputFolder;
    if (primaryMedia == null || baseFolder == null) return false;

    if (state.additionalFilePaths.isEmpty) {
      return _startSingle(primaryMedia, baseFolder);
    }
    return _startBatch(primaryMedia, baseFolder);
  }

  Future<bool> _startSingle(MediaFile media, String baseFolder) async {
    if (!await _hasEnoughDiskSpace([media], baseFolder)) return false;

    final job = ProcessingJob(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      sourceFile: media,
      outputFolder: await _resolveJobFolder(baseFolder, media, <String>{}),
      splitConfig: state.splitConfig,
      watermarkConfig: state.watermarkConfig,
      frameConfig: state.frameConfig,
      partLabelConfig: state.partLabelConfig,
    );

    emit(state.copyWith(currentJob: job, clearDiskSpaceWarning: true));
    await _jobSubscription?.cancel();
    _jobSubscription = _jobRunner.run(job).listen((updatedJob) {
      emit(state.copyWith(currentJob: updatedJob));
    });
    return true;
  }

  Future<bool> _startBatch(MediaFile primaryMedia, String baseFolder) async {
    final mediaFiles = [primaryMedia];
    for (final path in state.additionalFilePaths) {
      try {
        mediaFiles.add(await _ffprobeService.analyze(path));
      } on FFprobeException catch (e) {
        // A single unreadable file in a batch shouldn't block the rest
        // (original PRD §32's "unable to read" handling, applied per-file).
        debugPrint('Skipping unreadable batch file $path: $e');
      }
    }

    if (!await _hasEnoughDiskSpace(mediaFiles, baseFolder)) return false;

    // Shared across every file in this batch so two files that resolve to
    // the same desired folder name (e.g. same stripped name, different
    // extension) don't both claim it — pathExists() alone can't catch that,
    // since none of these folders exist on disk yet at this point; jobs run
    // (and their folders get created) strictly sequentially, well after all
    // of them have already been resolved here.
    final claimedFolders = <String>{};
    final jobs = <ProcessingJob>[];
    for (var i = 0; i < mediaFiles.length; i++) {
      final media = mediaFiles[i];
      jobs.add(ProcessingJob(
        id: '${DateTime.now().microsecondsSinceEpoch}-$i',
        sourceFile: media,
        outputFolder: await _resolveJobFolder(baseFolder, media, claimedFolders),
        splitConfig: state.splitConfig,
        watermarkConfig: state.watermarkConfig,
        frameConfig: state.frameConfig,
        partLabelConfig: state.partLabelConfig,
      ));
    }

    emit(state.copyWith(batchJobs: jobs, clearDiskSpaceWarning: true));
    await _jobSubscription?.cancel();
    _jobSubscription = _batchRunner.runAll(jobs).listen(
      (updatedJob) {
        final updated = state.batchJobs
            .map((j) => j.id == updatedJob.id ? updatedJob : j)
            .toList(growable: false);
        emit(state.copyWith(batchJobs: updated));
      },
      onDone: () {
        // Cancelling mid-batch stops BatchRunner before it ever starts the
        // remaining files, so they're still sitting at their initial
        // `queued` status — without this they'd stay "queued" forever
        // instead of reflecting that they were cancelled too.
        final finalized = state.batchJobs.map((j) {
          return j.status == JobStatus.queued ? j.copyWith(status: JobStatus.cancelled) : j;
        }).toList(growable: false);
        emit(state.copyWith(batchJobs: finalized));
      },
    );
    return true;
  }

  Future<bool> _hasEnoughDiskSpace(List<MediaFile> files, String baseFolder) async {
    final requiredBytes = (files.fold<int>(0, (sum, m) => sum + m.sizeBytes) * 1.1).round();
    final availableBytes = await _storageAccessor.availableDiskSpaceBytes(baseFolder);
    if (availableBytes < requiredBytes) {
      emit(state.copyWith(
        diskSpaceWarning: 'This job may need about ${FormatUtils.bytes(requiredBytes)}, '
            'but only ${FormatUtils.bytes(availableBytes)} is available in the selected folder.',
      ));
      return false;
    }
    return true;
  }

  /// [claimedFolders] tracks folder names already handed out earlier in the
  /// current batch resolution pass — needed alongside the on-disk
  /// [StorageAccessor.pathExists] check because none of these folders are
  /// actually created until each job runs, well after every job in the
  /// batch has already been resolved.
  Future<String> _resolveJobFolder(
    String baseFolder,
    MediaFile media,
    Set<String> claimedFolders,
  ) async {
    final desired = p.join(
      baseFolder,
      '${FormatUtils.stripExtension(media.name)}_${FormatUtils.isoDate(DateTime.now())}',
    );
    var candidate = desired;
    var suffix = 2;
    while (claimedFolders.contains(candidate) || await _storageAccessor.pathExists(candidate)) {
      candidate = '$desired ($suffix)';
      suffix++;
    }
    claimedFolders.add(candidate);
    return candidate;
  }

  /// Stops everything — the in-flight file and, in batch mode, the rest of
  /// the queue (a batch Cancel means "stop the whole job," not just the
  /// current file).
  void cancelProcessing() => _batchRunner.cancel();

  void reset() {
    unawaited(_jobSubscription?.cancel());
    emit(const WizardState());
  }

  @override
  Future<void> close() {
    unawaited(_jobSubscription?.cancel());
    return super.close();
  }
}
