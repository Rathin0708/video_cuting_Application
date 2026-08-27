import 'package:flutter/material.dart';

import '../../core/supported_formats.dart';

/// The large drag-and-drop target on the Home screen. Purely presentational —
/// file validation and acceptance lives in HomeScreen.
class DropZone extends StatelessWidget {
  const DropZone({super.key, required this.isDragging, required this.onBrowse});

  final bool isDragging;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
      decoration: BoxDecoration(
        color: isDragging
            ? colorScheme.primaryContainer.withValues(alpha: 0.4)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDragging ? colorScheme.primary : colorScheme.outlineVariant,
          width: isDragging ? 2 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.primary.withValues(alpha: 0.12),
            ),
            child: Icon(Icons.video_file_outlined, size: 40, color: colorScheme.primary),
          ),
          const SizedBox(height: 20),
          const Text(
            'Drag & Drop your media file here',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            'Supports ${SupportedFormats.all.join(', ')}',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onBrowse,
            icon: const Icon(Icons.folder_open),
            label: const Text('Browse Files'),
          ),
        ],
      ),
    );
  }
}
