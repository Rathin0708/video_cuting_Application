import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/core/format_utils.dart';
import 'package:mediasplit_pro/data/services/batch_runner.dart';
import 'package:mediasplit_pro/data/services/ffprobe_service.dart';
import 'package:mediasplit_pro/data/services/job_runner.dart';
import 'package:mediasplit_pro/presentation/wizard/wizard_cubit.dart';
import 'package:path/path.dart' as p;

import '../../support/fake_ffmpeg.dart';

WizardCubit _buildCubit({
  required Map<String, String> probeResponses,
  FakeStorageAccessor? storage,
}) {
  final storageAccessor = storage ?? FakeStorageAccessor();
  final jobRunner = JobRunner(
    ffmpegRunner: FakeFFmpegRunner(),
    storageAccessor: storageAccessor,
  );
  return WizardCubit(
    ffprobeService: FFprobeService(FakeFFprobeRunner(probeResponses)),
    jobRunner: jobRunner,
    batchRunner: BatchRunner(jobRunner: jobRunner),
    storageAccessor: storageAccessor,
  );
}

void main() {
  test('selectFile analyzes the file and populates mediaFile', () async {
    const path = r'C:\videos\Lecture.mp4';
    final cubit = _buildCubit(probeResponses: {path: sampleProbeJson(durationSeconds: 120)});
    addTearDown(cubit.close);

    await cubit.selectFile(path, 5000);

    expect(cubit.state.mediaFile, isNotNull);
    expect(cubit.state.mediaFile!.duration, const Duration(seconds: 120));
    expect(cubit.state.mediaAnalysisError, isNull);
  });

  test('startProcessing is blocked and reports a warning when disk space is insufficient', () async {
    const path = r'C:\videos\Lecture.mp4';
    final storage = FakeStorageAccessor(availableBytes: 10); // far below any real file's size
    final cubit = _buildCubit(
      probeResponses: {path: sampleProbeJson(durationSeconds: 120, sizeBytes: 1000000)},
      storage: storage,
    );
    addTearDown(cubit.close);

    await cubit.selectFile(path, 1000000);
    cubit.setOutputFolder(r'C:\out');

    final started = await cubit.startProcessing();

    expect(started, isFalse);
    expect(cubit.state.diskSpaceWarning, isNotNull);
    expect(cubit.state.currentJob, isNull);
  });

  test('startProcessing auto-suffixes the job folder when the desired one already exists', () async {
    const path = r'C:\videos\Lecture.mp4';
    final desiredFolder = p.join(r'C:\out', 'Lecture_${FormatUtils.isoDate(DateTime.now())}');
    final storage = FakeStorageAccessor(preexistingPaths: {desiredFolder});
    final cubit = _buildCubit(
      probeResponses: {path: sampleProbeJson(durationSeconds: 20)},
      storage: storage,
    );
    addTearDown(cubit.close);

    await cubit.selectFile(path, 1000);
    cubit.setOutputFolder(r'C:\out');

    final started = await cubit.startProcessing();

    expect(started, isTrue);
    expect(cubit.state.currentJob!.outputFolder, '$desiredFolder (2)');
  });

  test('batch mode analyzes every additional file and builds one job each', () async {
    const primary = r'C:\videos\A.mp4';
    const secondPath = r'C:\videos\B.mp4';
    const thirdPath = r'C:\videos\C.mp4';
    final cubit = _buildCubit(probeResponses: {
      primary: sampleProbeJson(durationSeconds: 20),
      secondPath: sampleProbeJson(durationSeconds: 30),
      thirdPath: sampleProbeJson(durationSeconds: 40),
    });
    addTearDown(cubit.close);

    await cubit.selectFile(primary, 1000, additionalPaths: [secondPath, thirdPath]);
    cubit.setOutputFolder(r'C:\out');

    final started = await cubit.startProcessing();

    expect(started, isTrue);
    expect(cubit.state.isBatchMode, isTrue);
    expect(cubit.state.batchJobs.length, 3);
    expect(
      cubit.state.batchJobs.map((j) => j.sourceFile.duration.inSeconds).toList(),
      [20, 30, 40],
    );
  });

  test('batch mode gives two files with the same stripped name distinct output folders', () async {
    // Same base name, different extension — both would resolve to the same
    // desired folder ('Clip_<date>') since neither exists on disk yet at
    // the point folders are assigned (jobs run, and their folders get
    // created, strictly sequentially and only after every job in the batch
    // has already been resolved).
    const primary = r'C:\videos\Clip.mp4';
    const secondPath = r'C:\videos\Clip.mov';
    final cubit = _buildCubit(probeResponses: {
      primary: sampleProbeJson(durationSeconds: 20),
      secondPath: sampleProbeJson(durationSeconds: 30),
    });
    addTearDown(cubit.close);

    await cubit.selectFile(primary, 1000, additionalPaths: [secondPath]);
    cubit.setOutputFolder(r'C:\out');

    final started = await cubit.startProcessing();

    expect(started, isTrue);
    final folders = cubit.state.batchJobs.map((j) => j.outputFolder).toList();
    expect(folders.toSet().length, 2, reason: 'each job must get its own folder, not overwrite the other');
    expect(folders[1], '${folders[0]} (2)');
  });

  test('batch mode skips a file that fails analysis instead of aborting the whole batch', () async {
    const primary = r'C:\videos\A.mp4';
    const unreadable = r'C:\videos\broken.mp4';
    // FakeFFprobeRunner throws StateError (not FFprobeException) for unregistered
    // paths, so register it with invalid JSON instead to trigger the real
    // FFprobeException path through FFprobeService's own parsing.
    final cubit = _buildCubit(probeResponses: {
      primary: sampleProbeJson(durationSeconds: 20),
      unreadable: 'not valid json',
    });
    addTearDown(cubit.close);

    await cubit.selectFile(primary, 1000, additionalPaths: [unreadable]);
    cubit.setOutputFolder(r'C:\out');

    final started = await cubit.startProcessing();

    expect(started, isTrue);
    expect(cubit.state.batchJobs.length, 1, reason: 'only the readable file becomes a job');
  });
}
