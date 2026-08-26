import 'package:equatable/equatable.dart';

import '../../domain/models/frame_config.dart';
import '../../domain/models/media_file.dart';
import '../../domain/models/part_label_config.dart';
import '../../domain/models/processing_job.dart';
import '../../domain/models/split_config.dart';
import '../../domain/models/watermark_config.dart';

/// Shared state for the single-file processing wizard (Home -> Media Details
/// -> Split Configuration -> Watermark Configuration -> Output Configuration
/// -> Processing -> Results). One file is in flight at a time in V1.0;
/// batch queuing (Phase 12) extends this rather than replacing it.
class WizardState extends Equatable {
  const WizardState({
    this.selectedFilePath,
    this.selectedFileSizeBytes,
    this.mediaFile,
    this.mediaAnalysisError,
    this.splitConfig = const SplitConfig(
      method: SplitMethod.byDuration,
      duration: Duration(seconds: 20),
    ),
    this.watermarkConfig = const WatermarkConfig(),
    this.frameConfig = const FrameConfig(),
    this.partLabelConfig = const PartLabelConfig(),
    this.outputFolder,
    this.currentJob,
    this.diskSpaceWarning,
    this.additionalFilePaths = const [],
    this.batchJobs = const [],
  });

  final String? selectedFilePath;
  final int? selectedFileSizeBytes;

  /// Extra files beyond the primary [selectedFilePath], picked together on
  /// the Home screen (original PRD §28). Empty means single-file mode.
  final List<String> additionalFilePaths;

  /// Populated by startProcessing() in batch mode (one entry per file);
  /// empty in single-file mode, where [currentJob] is used instead.
  final List<ProcessingJob> batchJobs;

  /// Populated by FFprobeService once Phase 4 lands. Null means "not yet analyzed".
  final MediaFile? mediaFile;
  final String? mediaAnalysisError;

  final SplitConfig splitConfig;
  final WatermarkConfig watermarkConfig;
  final FrameConfig frameConfig;
  final PartLabelConfig partLabelConfig;
  final String? outputFolder;

  /// Populated once processing starts (Phase 8). Null means no job has run yet.
  final ProcessingJob? currentJob;

  /// Set by startProcessing() when available disk space looks insufficient
  /// (original PRD §31). Blocks the start rather than merely warning, since
  /// there's no UI yet for the "Continue Anyway" override that PRD describes.
  final String? diskSpaceWarning;

  String? get selectedFileName =>
      selectedFilePath?.split(RegExp(r'[\\/]')).last;

  bool get hasSelectedFile => selectedFilePath != null;
  bool get canConfigureSplit => hasSelectedFile;
  bool get isBatchMode => additionalFilePaths.isNotEmpty;
  int get totalFileCount => additionalFilePaths.length + (hasSelectedFile ? 1 : 0);

  /// Requires a successfully analyzed [mediaFile] — JobRunner needs a real
  /// duration to plan clips, so "pending analysis" or a failed probe must
  /// block starting rather than silently producing zero clips. Additional
  /// batch files are analyzed lazily in startProcessing(), not gated here.
  bool get canStartProcessing => mediaFile != null && outputFolder != null;

  WizardState copyWith({
    String? selectedFilePath,
    int? selectedFileSizeBytes,
    MediaFile? mediaFile,
    bool clearMediaFile = false,
    String? mediaAnalysisError,
    bool clearMediaAnalysisError = false,
    SplitConfig? splitConfig,
    WatermarkConfig? watermarkConfig,
    FrameConfig? frameConfig,
    PartLabelConfig? partLabelConfig,
    String? outputFolder,
    ProcessingJob? currentJob,
    String? diskSpaceWarning,
    bool clearDiskSpaceWarning = false,
    List<String>? additionalFilePaths,
    List<ProcessingJob>? batchJobs,
  }) {
    return WizardState(
      selectedFilePath: selectedFilePath ?? this.selectedFilePath,
      selectedFileSizeBytes:
          selectedFileSizeBytes ?? this.selectedFileSizeBytes,
      mediaFile: clearMediaFile ? null : (mediaFile ?? this.mediaFile),
      mediaAnalysisError: clearMediaAnalysisError
          ? null
          : (mediaAnalysisError ?? this.mediaAnalysisError),
      splitConfig: splitConfig ?? this.splitConfig,
      watermarkConfig: watermarkConfig ?? this.watermarkConfig,
      frameConfig: frameConfig ?? this.frameConfig,
      partLabelConfig: partLabelConfig ?? this.partLabelConfig,
      outputFolder: outputFolder ?? this.outputFolder,
      currentJob: currentJob ?? this.currentJob,
      diskSpaceWarning:
          clearDiskSpaceWarning ? null : (diskSpaceWarning ?? this.diskSpaceWarning),
      additionalFilePaths: additionalFilePaths ?? this.additionalFilePaths,
      batchJobs: batchJobs ?? this.batchJobs,
    );
  }

  @override
  List<Object?> get props => [
        selectedFilePath,
        selectedFileSizeBytes,
        mediaFile,
        mediaAnalysisError,
        splitConfig,
        watermarkConfig,
        frameConfig,
        partLabelConfig,
        outputFolder,
        currentJob,
        diskSpaceWarning,
        additionalFilePaths,
        batchJobs,
      ];
}
