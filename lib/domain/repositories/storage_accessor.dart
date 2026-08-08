/// Platform seam for filesystem access. On Windows this is close to a
/// pass-through over plain paths. On Android/iOS (docs/MEDIASPLIT_PRO_MASTER_SPEC.md
/// §4.4) this is where Scoped Storage / SAF and security-scoped bookmark
/// handling would live, without SplitService or WatermarkService changing.
abstract class StorageAccessor {
  /// Resolves a user-picked source into a path FFmpeg can open directly.
  Future<String> resolveInputPath(String source);

  /// Ensures the output directory for a job exists and returns its path.
  Future<String> ensureOutputDirectory(String requestedPath);

  Future<int> availableDiskSpaceBytes(String path);

  Future<bool> pathExists(String path);

  Future<void> deleteFile(String path);
}
