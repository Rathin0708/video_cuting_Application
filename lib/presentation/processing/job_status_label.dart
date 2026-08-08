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
    return Text(
      labelFor(status),
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: status == JobStatus.failed ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }
}
