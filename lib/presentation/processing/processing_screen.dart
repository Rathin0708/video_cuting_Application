import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/format_utils.dart';
import '../../domain/models/processing_job.dart';
import '../results/results_screen.dart';
import '../wizard/wizard_cubit.dart';
import '../wizard/wizard_state.dart';
import 'batch_processing_view.dart';
import 'job_status_label.dart';
import 'progress_stat.dart';

class ProcessingScreen extends StatelessWidget {
  const ProcessingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WizardCubit, WizardState>(
      builder: (context, state) {
        if (state.isBatchMode) {
          return BatchProcessingView(jobs: state.batchJobs);
        }

        final job = state.currentJob;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Processing'),
            automaticallyImplyLeading: false,
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: job == null
                  ? const Center(child: CircularProgressIndicator())
                  : _JobProgressView(job: job),
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (job == null || job.status == JobStatus.running)
                    OutlinedButton(
                      onPressed: () => context.read<WizardCubit>().cancelProcessing(),
                      child: const Text('Cancel'),
                    ),
                  if (job != null &&
                      (job.status == JobStatus.cancelled || job.status == JobStatus.failed))
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Back'),
                    ),
                  if (job != null && job.status == JobStatus.completed) ...[
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute(builder: (_) => const ResultsScreen()),
                      ),
                      child: const Text('View Results'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _JobProgressView extends StatelessWidget {
  const _JobProgressView({required this.job});

  final ProcessingJob job;

  @override
  Widget build(BuildContext context) {
    final progress = job.progress;
    final errorColor = Theme.of(context).colorScheme.error;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('File: ${job.sourceFile.name}', style: const TextStyle(fontSize: 16)),
          if (job.status != JobStatus.running) ...[
            const SizedBox(height: 8),
            JobStatusLabel(status: job.status),
          ],
          const SizedBox(height: 24),
          LinearProgressIndicator(value: progress.overallPercent / 100),
          const SizedBox(height: 8),
          Text('${progress.overallPercent.toStringAsFixed(0)}%'),
          const SizedBox(height: 24),
          Wrap(
            spacing: 32,
            runSpacing: 16,
            children: [
              ProgressStat(label: 'Current Clip', value: '${progress.currentClip} / ${progress.totalClips}'),
              ProgressStat(label: 'Speed', value: '${progress.speedMultiplier.toStringAsFixed(1)}x'),
              ProgressStat(label: 'Elapsed', value: FormatUtils.duration(progress.elapsed)),
              ProgressStat(
                label: 'ETA',
                value: progress.etaEstimate != null ? FormatUtils.duration(progress.etaEstimate!) : '—',
              ),
            ],
          ),
          if (job.failedFiles.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '${job.failedFiles.length} clip(s) failed',
              style: TextStyle(color: errorColor, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            for (final failure in job.failedFiles)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${failure.outputPath.split(RegExp(r'[\\/]')).last}: ${failure.reason}',
                  style: TextStyle(color: errorColor, fontSize: 12),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
