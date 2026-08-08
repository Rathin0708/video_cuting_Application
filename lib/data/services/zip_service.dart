import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

/// Bundles completed clips into a ZIP after processing, without touching the
/// originals (original PRD §27). Runs in a background isolate via
/// [Isolate.run] since zipping hundreds of large clips is not instant and
/// must not block the UI isolate (original PRD §23).
class ZipService {
  const ZipService();

  Future<String> zipFiles({required List<String> filePaths, required String outputZipPath}) {
    return Isolate.run(() async {
      final encoder = ZipFileEncoder();
      encoder.create(outputZipPath);
      for (final path in filePaths) {
        encoder.addFileSync(File(path));
      }
      await encoder.close();
      return outputZipPath;
    });
  }
}
