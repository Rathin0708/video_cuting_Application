import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/batch_runner.dart';
import 'package:mediasplit_pro/data/services/job_runner.dart';
import 'package:mediasplit_pro/domain/models/processing_job.dart';

import '../../support/fake_ffmpeg.dart';

void main() {
  test('runs jobs strictly sequentially — never more than one FFmpeg process at a time', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    final batchRunner = BatchRunner(jobRunner: jobRunner);

    final jobA = buildTestJob(id: 'a', name: 'A.mp4', durationSeconds: 20, splitSeconds: 20);
    final jobB = buildTestJob(id: 'b', name: 'B.mp4', durationSeconds: 20, splitSeconds: 20);

    final events = <ProcessingJob>[];
    final sub = batchRunner.runAll([jobA, jobB]).listen(events.add);

    await flushMicrotasks();
    // Job A has exactly one clip; only its process should exist so far.
    expect(runner.processes.length, 1);
    expect(events.any((e) => e.id == 'b'), isFalse, reason: 'job B must not start before job A finishes');

    runner.processes[0].complete(0);
    await flushMicrotasks();

    expect(runner.processes.length, 2, reason: 'job B starts only after job A reaches a terminal status');
    runner.processes[1].complete(0);
    await flushMicrotasks();
    await sub.cancel();

    final jobAEvents = events.where((e) => e.id == 'a');
    final jobBEvents = events.where((e) => e.id == 'b');
    expect(jobAEvents.last.status, JobStatus.completed);
    expect(jobBEvents.last.status, JobStatus.completed);
  });

  test('cancel() during job A stops the whole batch — job B never starts', () async {
    final runner = FakeFFmpegRunner();
    final storage = FakeStorageAccessor();
    final jobRunner = JobRunner(ffmpegRunner: runner, storageAccessor: storage);
    final batchRunner = BatchRunner(jobRunner: jobRunner);

    final jobA = buildTestJob(id: 'a', name: 'A.mp4', durationSeconds: 20, splitSeconds: 20);
    final jobB = buildTestJob(id: 'b', name: 'B.mp4', durationSeconds: 20, splitSeconds: 20);

    final events = <ProcessingJob>[];
    final done = <void>[];
    final sub = batchRunner.runAll([jobA, jobB]).listen(events.add, onDone: () => done.add(null));

    await flushMicrotasks();
    expect(runner.processes.length, 1);

    batchRunner.cancel();
    expect(runner.processes[0].cancelCalled, isTrue);
    runner.processes[0].complete(-1);

    await flushMicrotasks();
    await sub.cancel();

    expect(done, isNotEmpty, reason: 'the batch stream must close once cancelled, not hang');
    expect(runner.processes.length, 1, reason: 'job B must never start once the batch is cancelled');
    expect(events.where((e) => e.id == 'a').last.status, JobStatus.cancelled);
  });
}
