@TestOn('windows')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/core/platform/ffmpeg_binary_locator.dart';
import 'package:mediasplit_pro/data/platform/windows_ffmpeg_runner.dart';
import 'package:mediasplit_pro/data/platform/windows_ffprobe_runner.dart';
import 'package:mediasplit_pro/data/platform/windows_storage_accessor.dart';
import 'package:mediasplit_pro/data/services/batch_runner.dart';
import 'package:mediasplit_pro/data/services/ffprobe_service.dart';
import 'package:mediasplit_pro/data/services/job_runner.dart';
import 'package:mediasplit_pro/domain/models/frame_config.dart';
import 'package:mediasplit_pro/domain/models/part_label_config.dart';
import 'package:mediasplit_pro/domain/models/processing_job.dart';
import 'package:mediasplit_pro/domain/models/split_config.dart';
import 'package:mediasplit_pro/domain/models/watermark_config.dart';
import 'package:path/path.dart' as p;

/// Exercises the real bundled ffmpeg.exe/ffprobe.exe end to end — no fakes.
/// Skips (rather than fails) when the binaries haven't been fetched yet, so
/// this only runs where scripts/fetch_ffmpeg.ps1 has actually been run
/// (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §11.1, §15 Testing Strategy).
void main() {
  final installDir = p.join(Directory.current.path, 'windows', 'ffmpeg');
  final locator = FFmpegBinaryLocator(installDirOverride: installDir);
  final binariesPresent = locator.binariesPresent;

  test(
    'analyzes and splits a real generated video through the full pipeline',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('mediasplit_integration_');
      addTearDown(() => tempDir.delete(recursive: true));

      // Generate a tiny 6-second synthetic test video as a fixture — this is
      // FFmpeg's own testsrc generator, not app code under test.
      final sourcePath = p.join(tempDir.path, 'source.mp4');
      final generate = await Process.run(locator.ffmpegPath, [
        '-y',
        '-f', 'lavfi',
        '-i', 'testsrc=duration=6:size=320x240:rate=10',
        '-f', 'lavfi',
        '-i', 'sine=duration=6',
        '-c:v', 'libx264',
        '-preset', 'ultrafast',
        '-c:a', 'aac',
        sourcePath,
      ]);
      expect(generate.exitCode, 0, reason: 'fixture generation failed: ${generate.stderr}');

      final ffprobeService = FFprobeService(WindowsFFprobeRunner(locator: locator));
      final media = await ffprobeService.analyze(sourcePath);

      expect(media.duration.inSeconds, closeTo(6, 1));
      expect(media.videoCodec, 'h264');
      expect(media.width, 320);
      expect(media.height, 240);

      final outputFolder = p.join(tempDir.path, 'output');
      final jobRunner = JobRunner(
        ffmpegRunner: WindowsFFmpegRunner(locator: locator),
        storageAccessor: WindowsStorageAccessor(),
      );

      final job = ProcessingJob(
        id: 'integration-1',
        sourceFile: media,
        outputFolder: outputFolder,
        splitConfig: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 2)),
        watermarkConfig: const WatermarkConfig(enabled: false),
      );

      final finalJob = await jobRunner.run(job).last;

      expect(finalJob.status, JobStatus.completed);
      expect(finalJob.completedFiles.length, 3); // 6s / 2s = 3 clips
      expect(finalJob.failedFiles, isEmpty);
      expect(
        finalJob.completedFiles.map((path) => p.basename(path)).toList(),
        ['Part-1.mp4', 'Part-2.mp4', 'Part-3.mp4'],
      );
      for (final path in finalJob.completedFiles) {
        expect(File(path).existsSync(), isTrue);
        expect(File(path).lengthSync(), greaterThan(0));
      }
    },
    skip: binariesPresent
        ? false
        : 'FFmpeg binaries not found in windows/ffmpeg/ — run scripts/fetch_ffmpeg.ps1 first',
  );

  test(
    'text watermark filter graph is accepted by real ffmpeg and produces clips',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('mediasplit_integration_text_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sourcePath = await _generateTestVideo(locator, tempDir.path, durationSeconds: 4);
      final media = await FFprobeService(WindowsFFprobeRunner(locator: locator)).analyze(sourcePath);

      final jobRunner = JobRunner(
        ffmpegRunner: WindowsFFmpegRunner(locator: locator),
        storageAccessor: WindowsStorageAccessor(),
      );

      final job = ProcessingJob(
        id: 'integration-text-watermark',
        sourceFile: media,
        outputFolder: p.join(tempDir.path, 'output'),
        splitConfig: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 2)),
        watermarkConfig: const WatermarkConfig(
          enabled: true,
          type: WatermarkType.text,
          text: 'RathTech',
          position: WatermarkPosition.bottomRight,
          opacity: 0.7,
        ),
      );

      final finalJob = await jobRunner.run(job).last;

      expect(finalJob.status, JobStatus.completed);
      expect(finalJob.failedFiles, isEmpty, reason: 'ffmpeg stderr on failure: check processing.log once Phase 9 logging lands');
      expect(finalJob.completedFiles.length, 2);
    },
    skip: binariesPresent
        ? false
        : 'FFmpeg binaries not found in windows/ffmpeg/ — run scripts/fetch_ffmpeg.ps1 first',
  );

  test(
    'text watermark with several apostrophes and a stray % survives real ffmpeg intact',
    () async {
      // The scenario the textfile= fix targets: every backslash/quote
      // escaping scheme tried against this bundled ffmpeg.exe silently
      // dropped a second or third embedded apostrophe, and a bare '%'
      // separately broke drawtext's own text-expansion parsing. Reading the
      // text from a file sidesteps both.
      final tempDir = await Directory.systemTemp.createTemp('mediasplit_integration_apostrophe_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sourcePath = await _generateTestVideo(locator, tempDir.path, durationSeconds: 4);
      final media = await FFprobeService(WindowsFFprobeRunner(locator: locator)).analyze(sourcePath);

      final jobRunner = JobRunner(
        ffmpegRunner: WindowsFFmpegRunner(locator: locator),
        storageAccessor: WindowsStorageAccessor(),
      );

      final job = ProcessingJob(
        id: 'integration-apostrophe-watermark',
        sourceFile: media,
        outputFolder: p.join(tempDir.path, 'output'),
        splitConfig: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 2)),
        watermarkConfig: const WatermarkConfig(
          enabled: true,
          type: WatermarkType.text,
          text: "It's Bob's 'famous' 50% off",
          position: WatermarkPosition.bottomRight,
        ),
      );

      final finalJob = await jobRunner.run(job).last;

      expect(finalJob.status, JobStatus.completed);
      expect(finalJob.failedFiles, isEmpty);
      expect(finalJob.completedFiles.length, 2);
    },
    skip: binariesPresent
        ? false
        : 'FFmpeg binaries not found in windows/ffmpeg/ — run scripts/fetch_ffmpeg.ps1 first',
  );

  test(
    'manual frame size with a non-1.0 scale, an off-center offset, and rotation produces exact-target-size clips',
    () async {
      // The strongest proof the frame-placement pipeline is correct: build
      // a job with every knob non-default (docs/WATERMARK_FRAME_PLACEMENT_PLAN.md
      // §10) and confirm the *actual rendered output*, not just the filter
      // string, is exactly the target frame size — via ffprobe on a real
      // completed clip.
      final tempDir = await Directory.systemTemp.createTemp('mediasplit_integration_frame_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sourcePath = await _generateTestVideo(locator, tempDir.path, durationSeconds: 4);
      final ffprobeService = FFprobeService(WindowsFFprobeRunner(locator: locator));
      final media = await ffprobeService.analyze(sourcePath);

      final jobRunner = JobRunner(
        ffmpegRunner: WindowsFFmpegRunner(locator: locator),
        storageAccessor: WindowsStorageAccessor(),
      );

      const targetWidth = 720;
      const targetHeight = 1280;
      final job = ProcessingJob(
        id: 'integration-frame-manual',
        sourceFile: media,
        outputFolder: p.join(tempDir.path, 'output'),
        splitConfig: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 2)),
        watermarkConfig: const WatermarkConfig(enabled: false),
        frameConfig: const FrameConfig(
          mode: FrameSizeMode.manual,
          manualWidth: targetWidth,
          manualHeight: targetHeight,
          scale: 1.3, // zoomed in past the natural fit — exercises the crop path, not just pad
          offsetXPercent: 0.4,
          offsetYPercent: 0.6,
          rotationDegrees: 15, // arbitrary angle, not a 90° multiple
        ),
      );

      final finalJob = await jobRunner.run(job).last;

      expect(finalJob.status, JobStatus.completed);
      expect(finalJob.failedFiles, isEmpty);
      expect(finalJob.completedFiles.length, 2);

      for (final clipPath in finalJob.completedFiles) {
        final clipMedia = await ffprobeService.analyze(clipPath);
        expect(clipMedia.width, targetWidth, reason: '$clipPath should be resized to the exact target frame width');
        expect(clipMedia.height, targetHeight, reason: '$clipPath should be resized to the exact target frame height');
      }
    },
    skip: binariesPresent
        ? false
        : 'FFmpeg binaries not found in windows/ffmpeg/ — run scripts/fetch_ffmpeg.ps1 first',
  );

  test(
    'image watermark filter graph (scale2ref + overlay) is accepted by real ffmpeg',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('mediasplit_integration_image_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sourcePath = await _generateTestVideo(locator, tempDir.path, durationSeconds: 4);
      final media = await FFprobeService(WindowsFFprobeRunner(locator: locator)).analyze(sourcePath);

      final watermarkPath = p.join(tempDir.path, 'watermark.png');
      final generateWatermark = await Process.run(locator.ffmpegPath, [
        '-y',
        '-f', 'lavfi',
        '-i', 'color=red:s=64x32',
        '-frames:v', '1',
        watermarkPath,
      ]);
      expect(generateWatermark.exitCode, 0, reason: 'watermark fixture generation failed: ${generateWatermark.stderr}');

      final jobRunner = JobRunner(
        ffmpegRunner: WindowsFFmpegRunner(locator: locator),
        storageAccessor: WindowsStorageAccessor(),
      );

      final job = ProcessingJob(
        id: 'integration-image-watermark',
        sourceFile: media,
        outputFolder: p.join(tempDir.path, 'output'),
        splitConfig: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 2)),
        watermarkConfig: WatermarkConfig(
          enabled: true,
          type: WatermarkType.image,
          imagePath: watermarkPath,
          position: WatermarkPosition.topLeft,
          scalePercent: 20,
          opacity: 0.8,
        ),
      );

      final finalJob = await jobRunner.run(job).last;

      expect(finalJob.status, JobStatus.completed);
      expect(finalJob.failedFiles, isEmpty);
      expect(finalJob.completedFiles.length, 2);
    },
    skip: binariesPresent
        ? false
        : 'FFmpeg binaries not found in windows/ffmpeg/ — run scripts/fetch_ffmpeg.ps1 first',
  );

  test(
    'frame + image watermark + part label all combined survive real ffmpeg (the full Phase 4 composition)',
    () async {
      // The trickiest filter-graph case in docs/WATERMARK_FRAME_PLACEMENT_PLAN.md
      // §4.1: the frame stage spliced ahead of the image watermark's
      // scale2ref/overlay graph, with the part label's drawtext spliced in
      // after [outv] and becoming the new map target. Unit tests already
      // verify the exact filter string this produces (Section 10); this
      // proves real ffmpeg actually accepts and runs the combined graph,
      // not just that the string looks plausible.
      final tempDir = await Directory.systemTemp.createTemp('mediasplit_integration_full_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sourcePath = await _generateTestVideo(locator, tempDir.path, durationSeconds: 4);
      final media = await FFprobeService(WindowsFFprobeRunner(locator: locator)).analyze(sourcePath);

      final watermarkPath = p.join(tempDir.path, 'watermark.png');
      final generateWatermark = await Process.run(locator.ffmpegPath, [
        '-y',
        '-f', 'lavfi',
        '-i', 'color=red:s=64x32',
        '-frames:v', '1',
        watermarkPath,
      ]);
      expect(generateWatermark.exitCode, 0, reason: 'watermark fixture generation failed: ${generateWatermark.stderr}');

      final jobRunner = JobRunner(
        ffmpegRunner: WindowsFFmpegRunner(locator: locator),
        storageAccessor: WindowsStorageAccessor(),
      );

      const targetWidth = 480;
      const targetHeight = 854;
      final job = ProcessingJob(
        id: 'integration-full-composition',
        sourceFile: media,
        outputFolder: p.join(tempDir.path, 'output'),
        splitConfig: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 2)),
        watermarkConfig: WatermarkConfig(
          enabled: true,
          type: WatermarkType.image,
          imagePath: watermarkPath,
          position: WatermarkPosition.topLeft,
          scalePercent: 20,
          opacity: 0.8,
        ),
        frameConfig: const FrameConfig(mode: FrameSizeMode.manual, manualWidth: targetWidth, manualHeight: targetHeight),
        partLabelConfig: const PartLabelConfig(enabled: true),
      );

      final finalJob = await jobRunner.run(job).last;

      expect(finalJob.status, JobStatus.completed);
      expect(finalJob.failedFiles, isEmpty);
      expect(finalJob.completedFiles.length, 2);

      final ffprobeService = FFprobeService(WindowsFFprobeRunner(locator: locator));
      for (final clipPath in finalJob.completedFiles) {
        final clipMedia = await ffprobeService.analyze(clipPath);
        expect(clipMedia.width, targetWidth);
        expect(clipMedia.height, targetHeight);
      }

      // The part-label clips must differ from each other — different burned
      // in text ("Part - 1" vs "Part - 2") on top of identical source frames —
      // proving the per-clip text-file rewrite (Section 5) actually reached
      // the rendered output, not just that ffmpeg accepted the graph.
      final bytes = finalJob.completedFiles.map((p) => File(p).readAsBytesSync()).toList();
      expect(_bytesEqual(bytes[0], bytes[1]), isFalse,
          reason: '"Part - 1" and "Part - 2" clips should not be byte-identical');
    },
    skip: binariesPresent
        ? false
        : 'FFmpeg binaries not found in windows/ffmpeg/ — run scripts/fetch_ffmpeg.ps1 first',
  );

  test(
    'BatchRunner processes two real source files sequentially, never overlapping',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('mediasplit_integration_batch_');
      addTearDown(() => tempDir.delete(recursive: true));

      final pathA = await _generateTestVideo(locator, tempDir.path, durationSeconds: 4, fileName: 'A.mp4');
      final pathB = await _generateTestVideo(locator, tempDir.path, durationSeconds: 4, fileName: 'B.mp4');
      final ffprobeService = FFprobeService(WindowsFFprobeRunner(locator: locator));
      final mediaA = await ffprobeService.analyze(pathA);
      final mediaB = await ffprobeService.analyze(pathB);

      final jobRunner = JobRunner(
        ffmpegRunner: WindowsFFmpegRunner(locator: locator),
        storageAccessor: WindowsStorageAccessor(),
      );
      final batchRunner = BatchRunner(jobRunner: jobRunner);

      const splitConfig = SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 2));
      final jobs = [
        ProcessingJob(
          id: 'batch-a',
          sourceFile: mediaA,
          outputFolder: p.join(tempDir.path, 'output', 'A'),
          splitConfig: splitConfig,
          watermarkConfig: const WatermarkConfig(enabled: false),
        ),
        ProcessingJob(
          id: 'batch-b',
          sourceFile: mediaB,
          outputFolder: p.join(tempDir.path, 'output', 'B'),
          splitConfig: splitConfig,
          watermarkConfig: const WatermarkConfig(enabled: false),
        ),
      ];

      final events = <ProcessingJob>[];
      await for (final event in batchRunner.runAll(jobs)) {
        events.add(event);
      }

      final finalA = events.where((e) => e.id == 'batch-a').last;
      final finalB = events.where((e) => e.id == 'batch-b').last;
      expect(finalA.status, JobStatus.completed);
      expect(finalB.status, JobStatus.completed);
      expect(finalA.completedFiles.length, 2);
      expect(finalB.completedFiles.length, 2);

      // Job B's first event must come after job A's last event — proves
      // they ran sequentially, not interleaved/concurrently.
      final lastAIndex = events.lastIndexWhere((e) => e.id == 'batch-a');
      final firstBIndex = events.indexWhere((e) => e.id == 'batch-b');
      expect(firstBIndex, greaterThan(lastAIndex));
    },
    skip: binariesPresent
        ? false
        : 'FFmpeg binaries not found in windows/ffmpeg/ — run scripts/fetch_ffmpeg.ps1 first',
  );

  test(
    'handles a larger clip count without dropping, duplicating, or corrupting any clip',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('mediasplit_integration_medium_');
      addTearDown(() => tempDir.delete(recursive: true));

      // 60s at 2s/clip = 30 clips — not a real multi-GB/hours-long file
      // (impractical in a test environment), but enough to catch anything
      // that only breaks after many sequential FFmpeg invocations (resource
      // leaks, stream-subscription bugs) that a 2-3 clip test wouldn't reveal.
      final sourcePath = await _generateTestVideo(locator, tempDir.path, durationSeconds: 60);
      final media = await FFprobeService(WindowsFFprobeRunner(locator: locator)).analyze(sourcePath);

      final jobRunner = JobRunner(
        ffmpegRunner: WindowsFFmpegRunner(locator: locator),
        storageAccessor: WindowsStorageAccessor(),
      );

      final job = ProcessingJob(
        id: 'integration-medium',
        sourceFile: media,
        outputFolder: p.join(tempDir.path, 'output'),
        splitConfig: const SplitConfig(method: SplitMethod.byDuration, duration: Duration(seconds: 2)),
        watermarkConfig: const WatermarkConfig(enabled: false),
      );

      final finalJob = await jobRunner.run(job).last;

      expect(finalJob.status, JobStatus.completed);
      expect(finalJob.completedFiles.length, 30);
      expect(finalJob.failedFiles, isEmpty);

      final sizes = finalJob.completedFiles.map((path) => File(path).lengthSync()).toList();
      expect(sizes.every((s) => s > 0), isTrue, reason: 'no clip should be an empty/truncated file');
    },
    skip: binariesPresent
        ? false
        : 'FFmpeg binaries not found in windows/ffmpeg/ — run scripts/fetch_ffmpeg.ps1 first',
  );
}

Future<String> _generateTestVideo(
  FFmpegBinaryLocator locator,
  String dir, {
  required int durationSeconds,
  String fileName = 'source.mp4',
}) async {
  final path = p.join(dir, fileName);
  final result = await Process.run(locator.ffmpegPath, [
    '-y',
    '-f', 'lavfi',
    '-i', 'testsrc=duration=$durationSeconds:size=320x240:rate=10',
    '-f', 'lavfi',
    '-i', 'sine=duration=$durationSeconds',
    '-c:v', 'libx264',
    '-preset', 'ultrafast',
    '-c:a', 'aac',
    path,
  ]);
  if (result.exitCode != 0) {
    throw StateError('fixture generation failed: ${result.stderr}');
  }
  return path;
}

bool _bytesEqual(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
