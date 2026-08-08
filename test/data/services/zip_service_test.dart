import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediasplit_pro/data/services/zip_service.dart';

void main() {
  test('zips the given files without touching originals, contents round-trip', () async {
    final tempDir = await Directory.systemTemp.createTemp('mediasplit_zip_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final file1 = File('${tempDir.path}/clip_001.txt')..writeAsStringSync('clip one');
    final file2 = File('${tempDir.path}/clip_002.txt')..writeAsStringSync('clip two');
    final zipPath = '${tempDir.path}/clips.zip';

    const service = ZipService();
    final resultPath = await service.zipFiles(
      filePaths: [file1.path, file2.path],
      outputZipPath: zipPath,
    );

    expect(resultPath, zipPath);
    expect(File(zipPath).existsSync(), isTrue);

    final archive = ZipDecoder().decodeBytes(File(zipPath).readAsBytesSync());
    final names = archive.files.map((f) => f.name).toSet();
    expect(names, {'clip_001.txt', 'clip_002.txt'});

    expect(file1.readAsStringSync(), 'clip one');
    expect(file2.readAsStringSync(), 'clip two');
  });
}
