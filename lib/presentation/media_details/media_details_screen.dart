import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/format_utils.dart';
import '../shared/section_header.dart';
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
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.layers_outlined, size: 20, color: Theme.of(context).colorScheme.secondary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${state.totalFileCount} files selected — the same split and '
                          'watermark settings will apply to all of them. Details below are '
                          'for the first file only.',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              const SectionHeader(icon: Icons.info_outline, label: 'Media Information'),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MediaInfoRow(
                        icon: Icons.description_outlined,
                        label: 'File Name',
                        value: state.selectedFileName ?? '—',
                      ),
                      MediaInfoRow(
                        icon: Icons.sd_storage_outlined,
                        label: 'File Size',
                        value: state.selectedFileSizeBytes != null
                            ? FormatUtils.bytes(state.selectedFileSizeBytes!)
                            : '—',
                      ),
                      MediaInfoRow(
                        icon: Icons.timer_outlined,
                        label: 'Duration',
                        value: media != null ? FormatUtils.duration(media.duration) : 'Pending analysis',
                      ),
                      MediaInfoRow(
                        icon: Icons.aspect_ratio_outlined,
                        label: 'Resolution',
                        value: media != null && !media.isAudioOnly
                            ? '${media.width} × ${media.height}'
                            : (media != null ? 'Audio only' : 'Pending analysis'),
                      ),
                      MediaInfoRow(
                        icon: Icons.videocam_outlined,
                        label: 'Video Codec',
                        value: media?.videoCodec ?? 'Pending analysis',
                      ),
                      MediaInfoRow(
                        icon: Icons.graphic_eq_outlined,
                        label: 'Audio Codec',
                        value: media?.audioCodec ?? 'Pending analysis',
                      ),
                      MediaInfoRow(
                        icon: Icons.speed_outlined,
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
