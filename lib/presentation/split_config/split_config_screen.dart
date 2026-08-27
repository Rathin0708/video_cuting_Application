import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/models/split_config.dart';
import '../shared/section_header.dart';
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
                const SectionHeader(icon: Icons.content_cut, label: 'Split Method'),
                const SizedBox(height: 12),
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
                const SizedBox(height: 28),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (config.method == SplitMethod.byDuration) ...[
                          const Text('Split every', style: TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 10),
                          DurationInput(
                            initialValue: config.duration ?? const Duration(seconds: 20),
                            onChanged: cubit.setSplitDuration,
                          ),
                        ] else ...[
                          const Text('Number of parts', style: TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 10),
                          _PartsCountField(
                            initialValue: config.numberOfParts,
                            onChanged: cubit.setSplitParts,
                          ),
                        ],
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.movie_filter_outlined,
                                  size: 18, color: Theme.of(context).colorScheme.secondary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  expectedClips != null
                                      ? 'Expected output: $expectedClips clips'
                                      : 'Expected output count will be shown once media analysis (Phase 4) is available.',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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

/// Owns its [TextEditingController] for the lifetime of the field so typing
/// doesn't rebuild it on every keystroke — a controller recreated inline in
/// `build()` (the previous approach) resets the cursor to the end of the
/// text after each character, making mid-string edits impossible.
class _PartsCountField extends StatefulWidget {
  const _PartsCountField({required this.initialValue, required this.onChanged});

  final int? initialValue;
  final ValueChanged<int> onChanged;

  @override
  State<_PartsCountField> createState() => _PartsCountFieldState();
}

class _PartsCountFieldState extends State<_PartsCountField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue?.toString() ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      child: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(border: OutlineInputBorder()),
        onChanged: (value) {
          final parts = int.tryParse(value);
          if (parts != null && parts > 0) widget.onChanged(parts);
        },
      ),
    );
  }
}
