import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/job_runner.dart';
import 'package:mediasplit_pro/domain/models/processing_job.dart';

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
