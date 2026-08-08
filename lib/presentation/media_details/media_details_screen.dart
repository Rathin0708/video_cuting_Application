import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/format_utils.dart';
import '../shared/wizard_scaffold.dart';
import '../split_config/split_config_screen.dart';
import '../wizard/wizard_cubit.dart';
import '../wizard/wizard_state.dart';
import 'media_info_row.dart';

class MediaDetailsScreen extends StatelessWidget {
  const MediaDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WizardCubit, WizardState>(
      builder: (context, state) {
        final media = state.mediaFile;
        return WizardScaffold(
          title: 'Media Information',
          onNext: state.hasSelectedFile
              ? () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SplitConfigScreen()),
                  )
              : null,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (state.isBatchMode) ...[
                Card(
                  color: Theme.of(context).colorScheme.secondaryContainer.withValues(alpha: 0.4),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '${state.totalFileCount} files selected — the same split and '
                      'watermark settings will apply to all of them. Details below are '
                      'for the first file only.',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MediaInfoRow(label: 'File Name', value: state.selectedFileName ?? '—'),
                      MediaInfoRow(
                        label: 'File Size',
                        value: state.selectedFileSizeBytes != null
                            ? FormatUtils.bytes(state.selectedFileSizeBytes!)
                            : '—',
                      ),
                      MediaInfoRow(
                        label: 'Duration',
                        value: media != null ? FormatUtils.duration(media.duration) : 'Pending analysis',
                      ),
                      MediaInfoRow(
                        label: 'Resolution',
                        value: media != null && !media.isAudioOnly
                            ? '${media.width} × ${media.height}'
                            : (media != null ? 'Audio only' : 'Pending analysis'),
                      ),
                      MediaInfoRow(
                        label: 'Video Codec',
                        value: media?.videoCodec ?? 'Pending analysis',
                      ),
                      MediaInfoRow(
                        label: 'Audio Codec',
                        value: media?.audioCodec ?? 'Pending analysis',
                      ),
                      MediaInfoRow(
                        label: 'Frame Rate',
                        value: media != null && !media.isAudioOnly
                            ? '${media.frameRate.toStringAsFixed(2)} FPS'
                            : (media != null ? '—' : 'Pending analysis'),
                      ),
                      if (state.mediaAnalysisError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          state.mediaAnalysisError!,
                          style: TextStyle(color: Theme.of(context).colorScheme.error),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
