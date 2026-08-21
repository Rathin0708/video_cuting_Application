import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/errors.dart';
import '../../domain/repositories/storage_accessor.dart';

/// Windows has no scoped-storage restrictions, so this is close to a
/// pass-through over plain paths (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §4.4).
class WindowsStorageAccessor implements StorageAccessor {
  @override
  Future<String> resolveInputPath(String source) async => source;

  @override
  Future<String> ensureOutputDirectory(String requestedPath) async {
    final dir = Directory(requestedPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  @override
  Future<int> availableDiskSpaceBytes(String path) async {
    final driveLetter = p.rootPrefix(path).replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (driveLetter.isEmpty) {
      throw StorageException('Could not determine drive letter for $path');
    }
    final result = await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      "(New-Object System.IO.DriveInfo('$driveLetter')).AvailableFreeSpace",
    ]);
    if (result.exitCode != 0) {
      throw StorageException('Unable to determine free disk space for $path');
    }
    final parsed = int.tryParse((result.stdout as String).trim());
    if (parsed == null) {
      throw StorageException('Unexpected disk-space output for $path');
    }
    return parsed;
  }

  @override
  Future<bool> pathExists(String path) async =>
      await File(path).exists() || await Directory(path).exists();

  @override
  Future<void> deleteFile(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<void> writeTextFile(String path, String content) async {
    await File(path).writeAsString(content, encoding: utf8);
  }
}
