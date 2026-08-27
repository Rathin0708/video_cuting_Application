import 'package:flutter/material.dart';

import '../../domain/models/processing_job.dart';

/// Shared status text used by both the single-file and batch Processing views.
class JobStatusLabel extends StatelessWidget {
  const JobStatusLabel({super.key, required this.status});

  final JobStatus status;

  static String labelFor(JobStatus status) => switch (status) {
        JobStatus.completed => 'Completed',
        JobStatus.cancelled => 'Cancelled',
        JobStatus.failed => 'Failed',
        JobStatus.queued => 'Queued',
        JobStatus.paused => 'Paused',
        JobStatus.running => 'Running',
      };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = switch (status) {
      JobStatus.completed => colorScheme.secondary,
      JobStatus.failed => colorScheme.error,
      JobStatus.cancelled => colorScheme.onSurfaceVariant,
      JobStatus.paused => const Color(0xFFE0A93B),
      JobStatus.queued => colorScheme.onSurfaceVariant,
      JobStatus.running => colorScheme.primary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        labelFor(status),
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: color),
      ),
    );
  }
}
