import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/models/watermark_config.dart';
import '../output_config/output_config_screen.dart';
import '../shared/wizard_scaffold.dart';
import '../wizard/wizard_cubit.dart';
import '../wizard/wizard_state.dart';
import 'position_grid.dart';

class WatermarkConfigScreen extends StatelessWidget {
  const WatermarkConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WizardCubit>();
    return BlocBuilder<WizardCubit, WizardState>(
      builder: (context, state) {
        final config = state.watermarkConfig;
        final isValid = !config.enabled ||
            (config.type == WatermarkType.text
                ? (config.text?.trim().isNotEmpty ?? false)
                : (config.imagePath?.isNotEmpty ?? false));

        return WizardScaffold(
          title: 'Watermark',
          onNext: isValid
              ? () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const OutputConfigScreen()),
                  )
              : null,
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Watermark'),
                  subtitle: const Text(
                    'Watermarking requires re-encoding every clip and is slower '
                    'than a plain split.',
                  ),
                  value: config.enabled,
                  onChanged: (value) =>
                      cubit.setWatermarkConfig(config.copyWith(enabled: value)),
                ),
                if (config.enabled) ...[
                  const SizedBox(height: 16),
                  SegmentedButton<WatermarkType>(
                    segments: const [
                      ButtonSegment(value: WatermarkType.text, label: Text('Text')),
                      ButtonSegment(value: WatermarkType.image, label: Text('Image')),
                    ],
                    selected: {config.type},
                    onSelectionChanged: (selection) =>
                        cubit.setWatermarkConfig(config.copyWith(type: selection.first)),
                  ),
                  const SizedBox(height: 24),
                  if (config.type == WatermarkType.text)
                    _WatermarkTextField(
                      initialValue: config.text ?? '',
                      onChanged: (value) =>
                          cubit.setWatermarkConfig(config.copyWith(text: value)),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            config.imagePath ?? 'No image selected',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: () async {
                            final result = await FilePicker.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
                            );
                            final path = result?.files.single.path;
                            if (path != null) {
                              cubit.setWatermarkConfig(config.copyWith(imagePath: path));
                            }
                          },
                          child: const Text('Browse'),
                        ),
                      ],
                    ),
                  const SizedBox(height: 32),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Position', style: TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          WatermarkPositionGrid(
                            selected: config.position,
                            onSelected: (position) =>
                                cubit.setWatermarkConfig(config.copyWith(position: position)),
                          ),
                        ],
                      ),
                      const SizedBox(width: 48),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Opacity: ${(config.opacity * 100).round()}%',
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            Slider(
                              value: config.opacity,
                              onChanged: (value) =>
                                  cubit.setWatermarkConfig(config.copyWith(opacity: value)),
                            ),
                            const SizedBox(height: 16),
                            Text('Size: ${config.scalePercent.round()}% of frame width',
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            Slider(
                              value: config.scalePercent,
                              min: 5,
                              max: 50,
                              onChanged: (value) =>
                                  cubit.setWatermarkConfig(config.copyWith(scalePercent: value)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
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
class _WatermarkTextField extends StatefulWidget {
  const _WatermarkTextField({required this.initialValue, required this.onChanged});

  final String initialValue;
  final ValueChanged<String> onChanged;

  @override
  State<_WatermarkTextField> createState() => _WatermarkTextFieldState();
}

class _WatermarkTextFieldState extends State<_WatermarkTextField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      decoration: const InputDecoration(
        labelText: 'Watermark text',
        border: OutlineInputBorder(),
      ),
      onChanged: widget.onChanged,
    );
  }
}
