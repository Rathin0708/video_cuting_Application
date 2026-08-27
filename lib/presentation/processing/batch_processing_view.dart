import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/models/processing_job.dart';
import '../results/results_screen.dart';
import '../wizard/wizard_cubit.dart';
import 'job_status_label.dart';

/// Batch variant of the Processing screen (original PRD §28) — one row per
/// file, each showing its own progress, rendered while
/// [WizardState.isBatchMode] is true. Files run strictly sequentially
/// (BatchRunner), so at most one row is ever actively progressing.
class BatchProcessingView extends StatelessWidget {
  const BatchProcessingView({super.key, required this.jobs});

  final List<ProcessingJob> jobs;

  bool get _allTerminal => jobs.every(
        (j) => j.status != JobStatus.running && j.status != JobStatus.queued,
      );

  @override
  Widget build(BuildContext context) {
    final doneCount = jobs.where((j) => j.status != JobStatus.running && j.status != JobStatus.queued).length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Processing ($doneCount / ${jobs.length} files)'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.all(24),
          itemCount: jobs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) => _BatchJobRow(job: jobs[index]),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (!_allTerminal)
                OutlinedButton(
                  onPressed: () => context.read<WizardCubit>().cancelProcessing(),
                  child: const Text('Cancel'),
                )
              else
                FilledButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const ResultsScreen()),
                  ),
                  child: const Text('View Results'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BatchJobRow extends StatelessWidget {
  const _BatchJobRow({required this.job});

  final ProcessingJob job;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(job.sourceFile.name, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 12),
                JobStatusLabel(status: job.status),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: job.progress.overallPercent / 100),
            const SizedBox(height: 4),
            Text(
              '${job.progress.overallPercent.toStringAsFixed(0)}% '
              '(${job.progress.currentClip} / ${job.progress.totalClips} clips)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
