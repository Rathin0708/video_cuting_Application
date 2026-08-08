import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'data/platform/windows_ffmpeg_runner.dart';
import 'data/platform/windows_ffprobe_runner.dart';
import 'data/platform/windows_storage_accessor.dart';
import 'data/services/batch_runner.dart';
import 'data/services/ffprobe_service.dart';
import 'data/services/hardware_accel_detector.dart';
import 'data/services/job_runner.dart';
import 'presentation/home/home_screen.dart';
import 'presentation/wizard/wizard_cubit.dart';

void main() {
  runApp(const MediaSplitProApp());
}

class MediaSplitProApp extends StatelessWidget {
  const MediaSplitProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final jobRunner = JobRunner(
          ffmpegRunner: WindowsFFmpegRunner(),
          storageAccessor: WindowsStorageAccessor(),
          hardwareAccelDetector: HardwareAccelDetector(),
        );
        return WizardCubit(
          ffprobeService: FFprobeService(WindowsFFprobeRunner()),
          jobRunner: jobRunner,
          batchRunner: BatchRunner(jobRunner: jobRunner),
          storageAccessor: WindowsStorageAccessor(),
        );
      },
      child: MaterialApp(
        title: 'MediaSplit Pro',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          useMaterial3: true,
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
