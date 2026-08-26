import 'package:equatable/equatable.dart';

import 'frame_config.dart';
import 'media_file.dart';
import 'part_label_config.dart';
import 'split_config.dart';
import 'watermark_config.dart';

enum JobStatus { queued, running, paused, completed, failed, cancelled }

class ClipFailure extends Equatable {
  const ClipFailure({required this.outputPath, required this.reason});

  final String outputPath;
  final String reason;

  @override
  List<Object?> get props => [outputPath, reason];
}

class JobProgress extends Equatable {
  const JobProgress({
    this.currentClip = 0,
    this.totalClips = 0,
    this.overallPercent = 0,
    this.speedMultiplier = 0,
    this.elapsed = Duration.zero,
    this.etaEstimate,
  });

  final int currentClip;
  final int totalClips;

  /// 0.0 to 100.0
  final double overallPercent;

  /// FFmpeg's reported encode speed, e.g. 2.8 means 2.8x real-time.
  final double speedMultiplier;
  final Duration elapsed;
  final Duration? etaEstimate;

  @override
  List<Object?> get props => [
        currentClip,
        totalClips,
        overallPercent,
        speedMultiplier,
        elapsed,
        etaEstimate,
      ];
}

class ProcessingJob extends Equatable {
  const ProcessingJob({
    required this.id,
    required this.sourceFile,
    required this.outputFolder,
    required this.splitConfig,
    required this.watermarkConfig,
    this.frameConfig = const FrameConfig(),
    this.partLabelConfig = const PartLabelConfig(),
    this.status = JobStatus.queued,
    this.progress = const JobProgress(),
    this.completedFiles = const [],
    this.failedFiles = const [],
  });

  final String id;
  final MediaFile sourceFile;
  final String outputFolder;
  final SplitConfig splitConfig;
  final WatermarkConfig watermarkConfig;
  final FrameConfig frameConfig;
  final PartLabelConfig partLabelConfig;

  final JobStatus status;
  final JobProgress progress;
  final List<String> completedFiles;
  final List<ClipFailure> failedFiles;

  ProcessingJob copyWith({
    JobStatus? status,
    JobProgress? progress,
    List<String>? completedFiles,
    List<ClipFailure>? failedFiles,
  }) {
    return ProcessingJob(
      id: id,
      sourceFile: sourceFile,
      outputFolder: outputFolder,
      splitConfig: splitConfig,
      watermarkConfig: watermarkConfig,
      frameConfig: frameConfig,
      partLabelConfig: partLabelConfig,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      completedFiles: completedFiles ?? this.completedFiles,
      failedFiles: failedFiles ?? this.failedFiles,
    );
  }

  @override
  List<Object?> get props => [
        id,
        sourceFile,
        outputFolder,
        splitConfig,
        watermarkConfig,
        frameConfig,
        partLabelConfig,
        status,
        progress,
        completedFiles,
        failedFiles,
      ];
}
