import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/models/split_config.dart';
import '../shared/wizard_scaffold.dart';
import '../watermark_config/watermark_config_screen.dart';
import '../wizard/wizard_cubit.dart';
import '../wizard/wizard_state.dart';
import 'duration_input.dart';
import 'split_method_card.dart';

class SplitConfigScreen extends StatelessWidget {
  const SplitConfigScreen({super.key});

  int? _expectedClipCount(WizardState state) {
    final totalSeconds = state.mediaFile?.duration.inSeconds;
    final config = state.splitConfig;
    if (config.method == SplitMethod.byParts) {
      return config.numberOfParts;
    }
    if (totalSeconds == null || config.duration == null || config.duration!.inSeconds == 0) {
      return null;
    }
    return (totalSeconds / config.duration!.inSeconds).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WizardCubit>();
    return BlocBuilder<WizardCubit, WizardState>(
      builder: (context, state) {
        final config = state.splitConfig;
        final isValid = config.method == SplitMethod.byDuration
            ? (config.duration?.inSeconds ?? 0) > 0
            : (config.numberOfParts ?? 0) > 0;
        final expectedClips = _expectedClipCount(state);

        return WizardScaffold(
          title: 'Split Configuration',
          onNext: isValid
              ? () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WatermarkConfigScreen()),
                  )
              : null,
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SplitMethodCard(
                        title: 'By Duration',
                        subtitle: 'Split every N seconds/minutes',
                        icon: Icons.timer_outlined,
                        selected: config.method == SplitMethod.byDuration,
                        onTap: () => cubit.setSplitMethod(SplitMethod.byDuration),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: SplitMethodCard(
                        title: 'By Number of Parts',
                        subtitle: 'Split into N equal parts',
                        icon: Icons.grid_view_outlined,
                        selected: config.method == SplitMethod.byParts,
                        onTap: () => cubit.setSplitMethod(SplitMethod.byParts),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                if (config.method == SplitMethod.byDuration) ...[
                  const Text('Split every', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  DurationInput(
                    initialValue: config.duration ?? const Duration(seconds: 20),
                    onChanged: cubit.setSplitDuration,
                  ),
                ] else ...[
                  const Text('Number of parts', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      controller: TextEditingController(
                        text: config.numberOfParts?.toString() ?? '',
                      ),
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      onChanged: (value) {
                        final parts = int.tryParse(value);
                        if (parts != null && parts > 0) cubit.setSplitParts(parts);
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Card(
                  color: Theme.of(context).colorScheme.secondaryContainer.withValues(alpha: 0.4),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      expectedClips != null
                          ? 'Expected output: $expectedClips clips'
                          : 'Expected output count will be shown once media analysis (Phase 4) is available.',
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
