import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

import '../../core/format_utils.dart';
import '../../data/services/zip_service.dart';
import '../home/home_screen.dart';
import '../processing/job_status_label.dart';
import '../wizard/wizard_cubit.dart';
import '../wizard/wizard_state.dart';

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  static const _zipService = ZipService();
  bool _isZipping = false;
  String? _zipPath;

  Future<void> _openFolder(String folder) async {
    await Process.run('explorer', [folder]);
  }

  Future<void> _createZip({
    required List<String> completedFiles,
    required String zipPath,
  }) async {
    setState(() => _isZipping = true);
    try {
      await _zipService.zipFiles(filePaths: completedFiles, outputZipPath: zipPath);
      if (mounted) setState(() => _zipPath = zipPath);
    } finally {
      if (mounted) setState(() => _isZipping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WizardCubit, WizardState>(
      builder: (context, state) {
        return state.isBatchMode
            ? _buildBatchResults(context, state)
            : _buildSingleResults(context, state);
      },
    );
  }

  Widget _buildSingleResults(BuildContext context, WizardState state) {
    final job = state.currentJob;
    return _ResultsScaffold(
      summary: job != null
          ? '${job.completedFiles.length} files created, ${job.failedFiles.length} failed'
          : 'No job has completed yet.',
      zipPath: _zipPath,
      isZipping: _isZipping,
      onOpenFolder: job != null ? () => _openFolder(job.outputFolder) : null,
      onCreateZip: job != null && job.completedFiles.isNotEmpty && !_isZipping
          ? () => _createZip(
                completedFiles: job.completedFiles,
                zipPath: p.join(
                  job.outputFolder,
                  '${FormatUtils.stripExtension(job.sourceFile.name)}_Clips.zip',
                ),
              )
          : null,
    );
  }

  Widget _buildBatchResults(BuildContext context, WizardState state) {
    final jobs = state.batchJobs;
    final allCompleted = jobs.expand((j) => j.completedFiles).toList();
    final allFailed = jobs.fold<int>(0, (sum, j) => sum + j.failedFiles.length);

    return _ResultsScaffold(
      summary: '${allCompleted.length} files created across ${jobs.length} source files, '
          '$allFailed clip(s) failed',
      zipPath: _zipPath,
      isZipping: _isZipping,
      onOpenFolder: state.outputFolder != null ? () => _openFolder(state.outputFolder!) : null,
      onCreateZip: state.outputFolder != null && allCompleted.isNotEmpty && !_isZipping
          ? () => _createZip(
                completedFiles: allCompleted,
                zipPath: p.join(
                  state.outputFolder!,
                  'MediaSplit_Clips_${FormatUtils.isoDate(DateTime.now())}.zip',
                ),
              )
          : null,
      extra: Column(
        children: jobs
            .map((job) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 220,
                        child: Text(job.sourceFile.name, overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 12),
                      JobStatusLabel(status: job.status),
                      const SizedBox(width: 12),
                      Text('${job.completedFiles.length} clips'),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }
}

/// Shared shell for both single-file and batch results — only the summary
/// text, actions, and optional per-file breakdown differ.
class _ResultsScaffold extends StatelessWidget {
  const _ResultsScaffold({
    required this.summary,
    required this.zipPath,
    required this.isZipping,
    required this.onOpenFolder,
    required this.onCreateZip,
    this.extra,
  });

  final String summary;
  final String? zipPath;
  final bool isZipping;
  final VoidCallback? onOpenFolder;
  final VoidCallback? onCreateZip;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Completed'), automaticallyImplyLeading: false),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.14),
                  ),
                  child: Icon(Icons.check_circle, size: 52, color: Theme.of(context).colorScheme.secondary),
                ),
                const SizedBox(height: 20),
                Text(summary, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                if (extra != null) ...[
                  const SizedBox(height: 16),
                  extra!,
                ],
                if (zipPath != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'ZIP created: $zipPath',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 32),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: onOpenFolder,
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Open Output Folder'),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: onCreateZip,
                      icon: isZipping
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.archive_outlined),
                      label: Text(isZipping ? 'Zipping…' : 'Create ZIP'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: () {
                        context.read<WizardCubit>().reset();
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const HomeScreen()),
                          (route) => false,
                        );
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Start New Job'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
