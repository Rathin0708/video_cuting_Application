import '../../domain/models/processing_job.dart';
import 'job_runner.dart';

/// Runs multiple [ProcessingJob]s strictly one after another — never more
/// than one FFmpeg process at a time (original PRD §28: unlimited
/// concurrent FFmpeg processes can exhaust CPU/RAM/disk I/O). "Controlled
/// concurrency" for V1.0 means a concurrency of exactly 1; a bounded worker
/// pool is future scope if profiling ever shows sequential processing is
/// the bottleneck (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §12 — CPU-bound
/// re-encode is already the expensive part per clip, not idle time between
/// files).
class BatchRunner {
  BatchRunner({required JobRunner jobRunner}) : _jobRunner = jobRunner;

  final JobRunner _jobRunner;
  bool _cancelRequested = false;

  /// Emits every progress update from every job, in submission order, one
  /// job fully finishing (completed/cancelled/failed) before the next starts.
  Stream<ProcessingJob> runAll(List<ProcessingJob> jobs) async* {
    _cancelRequested = false;
    for (final job in jobs) {
      if (_cancelRequested) break;
      yield* _jobRunner.run(job);
    }
  }

  /// Cancels the in-flight job and stops the remaining queue — a batch
  /// Cancel means "stop everything," not just the current file.
  void cancel() {
    _cancelRequested = true;
    _jobRunner.cancel();
  }
}
