import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/job_runner.dart';
import 'package:mediasplit_pro/domain/models/part_label_config.dart';
import 'package:mediasplit_pro/domain/models/processing_job.dart';
import 'package:mediasplit_pro/domain/models/watermark_config.dart';

import '../../support/fake_ffmpeg.dart';

void main() {
  test('processes clips sequentially and reports completion with progress updates', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    final job = buildTestJob(durationSeconds: 40, splitSeconds: 20);

    final events = <ProcessingJob>[];
    final sub = jobRunner.run(job).listen(events.add);

    await flushMicrotasks();
    expect(runner.processes.length, 1, reason: 'clip 1 should have started');
    runner.processes[0].emitLine('speed=2.50x');
    await flushMicrotasks();
    runner.processes[0].complete(0);

    await flushMicrotasks();
    expect(runner.processes.length, 2, reason: 'clip 2 should start after clip 1 finishes');
    runner.processes[1].complete(0);

    await flushMicrotasks();
    await sub.cancel();

    expect(events.last.status, JobStatus.completed);
    expect(events.last.completedFiles.length, 2);
    expect(events.last.failedFiles, isEmpty);
    expect(events.any((e) => e.progress.speedMultiplier == 2.5), isTrue);
    expect(storage.ensuredDirs, contains(job.outputFolder));
  });

  test('a failed clip is recorded as failed and does not stop the rest of the job', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    final job = buildTestJob(durationSeconds: 40, splitSeconds: 20);

    final events = <ProcessingJob>[];
    final sub = jobRunner.run(job).listen(events.add);

    await flushMicrotasks();
    runner.processes[0].complete(1); // nonzero exit = ffmpeg failure
    await flushMicrotasks();
    expect(runner.processes.length, 2, reason: 'job continues to the next clip after one fails');
    runner.processes[1].complete(0);
    await flushMicrotasks();
    await sub.cancel();

    expect(events.last.status, JobStatus.completed);
    expect(events.last.completedFiles.length, 1);
    expect(events.last.failedFiles.length, 1);
    expect(storage.deletedPaths, hasLength(1), reason: "the failed clip's partial output is discarded");
  });

  test('a failed clip records the real ffmpeg error, not just the exit code', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    final job = buildTestJob(durationSeconds: 20, splitSeconds: 20);

    final events = <ProcessingJob>[];
    final sub = jobRunner.run(job).listen(events.add);

    await flushMicrotasks();
    runner.processes[0].emitLine('[AVFilterGraph] Error parsing a filter description');
    runner.processes[0].emitLine('Error opening output files: Invalid argument');
    await flushMicrotasks();
    runner.processes[0].complete(1);
    await flushMicrotasks();
    await sub.cancel();

    final reason = events.last.failedFiles.single.reason;
    expect(reason, contains('exited with code 1'));
    expect(reason, contains('Error parsing a filter description'));
    expect(reason, contains('Error opening output files: Invalid argument'));
  });

  test('a text watermark writes the raw, unescaped text to a file and references it via textfile=', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    const rawText = "It's Bob's 'famous' 50% off"; // multiple apostrophes + a stray '%'
    final job = buildTestJob(
      durationSeconds: 20,
      splitSeconds: 20,
      watermarkConfig: const WatermarkConfig(enabled: true, type: WatermarkType.text, text: rawText),
    );

    final sub = jobRunner.run(job).listen((_) {});
    await flushMicrotasks();

    // Exactly one text file was written, and it holds the text completely
    // unescaped — there's no filter-string quoting for it to survive,
    // since it's read as raw file content rather than an inline literal.
    expect(storage.writtenTextFiles.values, [rawText]);
    final args = runner.startedArgs.single;
    final vfIndex = args.indexOf('-vf');
    expect(vfIndex, greaterThanOrEqualTo(0));
    expect(args[vfIndex + 1], contains('textfile='));
    expect(args[vfIndex + 1], isNot(contains("text='")), reason: "text='...' would need the broken inline escaping");

    runner.processes[0].complete(0);
    await flushMicrotasks();
    await sub.cancel();

    // The temp watermark file is cleaned up once the job reaches a terminal state.
    final writtenPath = storage.writtenTextFiles.keys.single;
    expect(storage.deletedPaths, contains(writtenPath));
  });

  test('the part label rewrites its text file per clip: "Part - 1", then "Part - 2"', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    final job = buildTestJob(
      durationSeconds: 40,
      splitSeconds: 20, // 2 clips
      partLabelConfig: const PartLabelConfig(enabled: true),
    );

    final sub = jobRunner.run(job).listen((_) {});
    await flushMicrotasks();

    // Clip 1's command must already carry the part-label drawtext filter,
    // and the file it reads from must hold "Part - 1" by the time ffmpeg runs.
    expect(runner.startedArgs, hasLength(1));
    final firstVf = runner.startedArgs[0][runner.startedArgs[0].indexOf('-vf') + 1];
    expect(firstVf, contains('drawtext='));
    expect(storage.textFileWriteHistory.map((e) => e.value), ['Part - 1']);

    runner.processes[0].complete(0);
    await flushMicrotasks();

    expect(runner.startedArgs, hasLength(2), reason: 'clip 2 should have started after clip 1 finished');
    expect(storage.textFileWriteHistory.map((e) => e.value), ['Part - 1', 'Part - 2']);
    // Same file path rewritten each time, not a new file per clip.
    expect(storage.textFileWriteHistory.map((e) => e.key).toSet(), hasLength(1));

    runner.processes[1].complete(0);
    await flushMicrotasks();
    await sub.cancel();

    // Cleaned up once the job reaches a terminal state.
    final partLabelPath = storage.textFileWriteHistory.first.key;
    expect(storage.deletedPaths, contains(partLabelPath));
  });

  test('the part label is not written or referenced when disabled — no behavior change', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    final job = buildTestJob(durationSeconds: 20, splitSeconds: 20); // partLabelConfig defaults to disabled

    final sub = jobRunner.run(job).listen((_) {});
    await flushMicrotasks();
    runner.processes[0].complete(0);
    await flushMicrotasks();
    await sub.cancel();

    expect(storage.textFileWriteHistory, isEmpty);
    // No re-encode is forced by a disabled part label — stream copy stays available.
    expect(runner.startedArgs.single, contains('copy'));
  });

  test('cancel() stops the job after the in-flight clip and discards its partial output', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    final job = buildTestJob(durationSeconds: 40, splitSeconds: 20);

    final events = <ProcessingJob>[];
    final sub = jobRunner.run(job).listen(events.add);

    await flushMicrotasks();
    expect(runner.processes.length, 1);

    jobRunner.cancel();
    expect(runner.processes[0].cancelCalled, isTrue);
    runner.processes[0].complete(-1); // simulate the killed process actually exiting

    await flushMicrotasks();
    await sub.cancel();

    expect(events.last.status, JobStatus.cancelled);
    expect(runner.processes.length, 1, reason: 'clip 2 must never start once cancelled');
    expect(storage.deletedPaths, hasLength(1));
  });
}
