import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/models/frame_config.dart';
import '../../domain/models/watermark_config.dart';
import '../output_config/output_config_screen.dart';
import '../shared/section_header.dart';
import '../shared/wizard_scaffold.dart';
import '../wizard/wizard_cubit.dart';
import '../wizard/wizard_state.dart';
import 'frame_canvas_editor.dart';
import 'position_grid.dart';

class WatermarkConfigScreen extends StatelessWidget {
  const WatermarkConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WizardCubit>();
    return BlocBuilder<WizardCubit, WizardState>(
      builder: (context, state) {
        final config = state.watermarkConfig;
        final frameConfig = state.frameConfig;
        final partLabelConfig = state.partLabelConfig;
        final mediaFile = state.mediaFile;
        final hasVideo = mediaFile != null && !mediaFile.isAudioOnly;
        // The canvas's "frame" defaults to the source's own dimensions when
        // frame customization is off — the part label still needs a
        // coordinate space to be positioned within regardless of mode.
        final (canvasFrameWidth, canvasFrameHeight) =
            frameConfig.targetSize ?? (mediaFile?.width ?? 0, mediaFile?.height ?? 0);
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
                if (hasVideo) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                  const SectionHeader(icon: Icons.crop_free, label: 'Frame Size'),
                  const SizedBox(height: 12),
                  SegmentedButton<FrameSizeMode>(
                    segments: const [
                      ButtonSegment(value: FrameSizeMode.original, label: Text('Original')),
                      ButtonSegment(value: FrameSizeMode.instagramReel, label: Text('Instagram Reel')),
                      ButtonSegment(value: FrameSizeMode.manual, label: Text('Manual')),
                    ],
                    selected: {frameConfig.mode},
                    onSelectionChanged: (selection) =>
                        cubit.setFrameConfig(frameConfig.copyWith(mode: selection.first)),
                  ),
                  if (frameConfig.mode != FrameSizeMode.original) ...[
                    const SizedBox(height: 16),
                    if (frameConfig.mode == FrameSizeMode.manual)
                      Row(
                        children: [
                          _NumericField(
                            label: 'Width',
                            initialValue: frameConfig.manualWidth.toDouble(),
                            allowDecimal: false,
                            onChanged: (value) =>
                                cubit.setFrameConfig(frameConfig.copyWith(manualWidth: value.round())),
                          ),
                          const SizedBox(width: 12),
                          _NumericField(
                            label: 'Height',
                            initialValue: frameConfig.manualHeight.toDouble(),
                            allowDecimal: false,
                            onChanged: (value) =>
                                cubit.setFrameConfig(frameConfig.copyWith(manualHeight: value.round())),
                          ),
                        ],
                      )
                    else
                      Text(
                        '1080 × 1920 (9:16)',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                  ],
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show Part Number'),
                    subtitle: const Text('Burns "Part - 1", "Part - 2", ... into each clip, positioned below.'),
                    value: partLabelConfig.enabled,
                    onChanged: (value) =>
                        cubit.setPartLabelConfig(partLabelConfig.copyWith(enabled: value)),
                  ),
                  const SizedBox(height: 8),
                  const SectionHeader(icon: Icons.open_with, label: 'Placement'),
                  const SizedBox(height: 8),
                  FrameCanvasEditor(
                    frameConfig: frameConfig,
                    sourceWidth: mediaFile.width,
                    sourceHeight: mediaFile.height,
                    frameWidth: canvasFrameWidth,
                    frameHeight: canvasFrameHeight,
                    onChanged: cubit.setFrameConfig,
                    partLabelConfig: partLabelConfig,
                    onPartLabelChanged: cubit.setPartLabelConfig,
                  ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                const SectionHeader(icon: Icons.branding_watermark_outlined, label: 'Watermark'),
                const SizedBox(height: 4),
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

/// Plain numeric input for frame placement values (Phase 1 of
/// docs/WATERMARK_FRAME_PLACEMENT_PLAN.md — replaced by the drag/zoom/rotate
/// canvas in Phase 2). Owns its [TextEditingController] for the lifetime of
/// the field, matching [_WatermarkTextField]/[_PartsCountField]'s pattern —
/// a controller recreated inline in `build()` resets the cursor to the end
/// on every keystroke, making mid-string edits impossible.
class _NumericField extends StatefulWidget {
  const _NumericField({
    required this.label,
    required this.initialValue,
    required this.onChanged,
    this.allowDecimal = true,
  });

  final String label;
  final double initialValue;
  final ValueChanged<double> onChanged;
  final bool allowDecimal;

  @override
  State<_NumericField> createState() => _NumericFieldState();
}

class _NumericFieldState extends State<_NumericField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatted(widget.initialValue));
  }

  String _formatted(double value) => widget.allowDecimal ? _trimmed(value) : value.round().toString();

  /// Drops a trailing ".0" so a whole-number default (e.g. scale = 1.0)
  /// doesn't show as "1.0" before the user has touched the field.
  String _trimmed(double value) =>
      value == value.roundToDouble() ? value.round().toString() : value.toString();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pattern = widget.allowDecimal ? r'^\d*\.?\d*$' : r'^\d*$';
    return SizedBox(
      width: 110,
      child: TextField(
        controller: _controller,
        keyboardType: TextInputType.numberWithOptions(decimal: widget.allowDecimal),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(pattern))],
        decoration: InputDecoration(labelText: widget.label, border: const OutlineInputBorder()),
        onChanged: (value) {
          final parsed = double.tryParse(value);
          if (parsed != null) widget.onChanged(parsed);
        },
      ),
    );
  }
}
