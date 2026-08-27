import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/supported_formats.dart';
import '../media_details/media_details_screen.dart';
import '../wizard/wizard_cubit.dart';
import 'drop_zone.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isDragging = false;
  String? _rejectionMessage;

  Future<void> _browseFiles() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: SupportedFormats.all,
      allowMultiple: true,
    );
    if (result == null) return;
    _acceptFiles(result.files.map((f) => f.path).whereType<String>().toList());
  }

  void _onDragDone(DropDoneDetails details) {
    if (details.files.isEmpty) return;
    _acceptFiles(details.files.map((f) => f.path).toList());
  }

  /// Splits [paths] into supported/unsupported by extension, queues the
  /// supported ones (first as primary, rest as batch — original PRD §28),
  /// and surfaces a rejection message for anything skipped.
  void _acceptFiles(List<String> paths) {
    final supported = <String>[];
    final rejected = <String>[];
    for (final path in paths) {
      final extension = path.split('.').last;
      if (SupportedFormats.all.contains(extension.toLowerCase())) {
        supported.add(path);
      } else {
        rejected.add(path.split(RegExp(r'[\\/]')).last);
      }
    }

    setState(() {
      _rejectionMessage = rejected.isEmpty
          ? null
          : 'Skipped unsupported file(s): ${rejected.join(', ')}. '
              'Supported: ${SupportedFormats.all.join(', ')}.';
    });

    if (supported.isEmpty) return;

    final primary = supported.first;
    final sizeBytes = File(primary).lengthSync();
    context.read<WizardCubit>().selectFile(
          primary,
          sizeBytes,
          additionalPaths: supported.skip(1).toList(),
        );

    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MediaDetailsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Soft brand-colored glow behind the hero content, matching the
          // landing page's hero treatment — purely decorative.
          Positioned(
            top: -180,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: 420,
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    colors: [Color(0x336D5BFF), Colors.transparent],
                    radius: 0.7,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset('assets/branding/app_logo.png', width: 56, height: 56),
                      const SizedBox(height: 16),
                      const Text(
                        'MediaSplit Pro',
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Split, watermark, and reframe your videos — 100% offline.',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 40),
                      DropTarget(
                        onDragEntered: (_) => setState(() => _isDragging = true),
                        onDragExited: (_) => setState(() => _isDragging = false),
                        onDragDone: _onDragDone,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DropZone(
                              isDragging: _isDragging,
                              onBrowse: _browseFiles,
                            ),
                            if (_rejectionMessage != null) ...[
                              const SizedBox(height: 16),
                              Text(
                                _rejectionMessage!,
                                style: TextStyle(color: Theme.of(context).colorScheme.error),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
