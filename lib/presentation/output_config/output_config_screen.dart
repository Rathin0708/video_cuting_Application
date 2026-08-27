import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/format_utils.dart';
import '../processing/processing_screen.dart';
import '../shared/section_header.dart';
import '../shared/wizard_scaffold.dart';
import '../wizard/wizard_cubit.dart';
import '../wizard/wizard_state.dart';
import 'config_summary.dart';

class OutputConfigScreen extends StatelessWidget {
  const OutputConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WizardCubit>();
    return BlocBuilder<WizardCubit, WizardState>(
      builder: (context, state) {
        return WizardScaffold(
          title: 'Output & Review',
          nextLabel: state.isBatchMode ? 'PROCESS ALL' : 'START SPLITTING',
          onNext: state.canStartProcessing
              ? () async {
                  final started = await cubit.startProcessing();
                  if (started && context.mounted) {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ProcessingScreen()),
                    );
                  }
                }
              : null,
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(icon: Icons.folder_outlined, label: 'Output Folder'),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                state.outputFolder ?? 'No folder selected',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 12),
                            OutlinedButton(
                              onPressed: () async {
                                final folder = await FilePicker.getDirectoryPath();
                                if (folder != null) cubit.setOutputFolder(folder);
                              },
                              child: const Text('Browse'),
                            ),
                          ],
                        ),
                        if (state.outputFolder != null && state.selectedFileName != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Files will be created in a dedicated subfolder for this job, e.g. '
                            '${state.outputFolder}\\${FormatUtils.stripExtension(state.selectedFileName!)}_<date>\\',
                            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                          ),
                        ],
                        if (state.diskSpaceWarning != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            state.diskSpaceWarning!,
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                const SectionHeader(icon: Icons.fact_check_outlined, label: 'Review'),
                const SizedBox(height: 12),
                ConfigSummary(
                  fileName: state.isBatchMode
                      ? '${state.selectedFileName} (+${state.additionalFilePaths.length} more)'
                      : state.selectedFileName,
                  splitConfig: state.splitConfig,
                  watermarkConfig: state.watermarkConfig,
                  frameConfig: state.frameConfig,
                  partLabelConfig: state.partLabelConfig,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
