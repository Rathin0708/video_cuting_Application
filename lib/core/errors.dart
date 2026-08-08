/// Domain-level exceptions raised by the platform layer. Presentation code
/// catches these and maps them to the user-friendly messages from
/// docs/MEDIASPLIT_PRO_MASTER_SPEC.md §13; the messages here are for logs.
class FFprobeException implements Exception {
  FFprobeException(this.message);
  final String message;
  @override
  String toString() => 'FFprobeException: $message';
}

class FFmpegException implements Exception {
  FFmpegException(this.message);
  final String message;
  @override
  String toString() => 'FFmpegException: $message';
}

class StorageException implements Exception {
  StorageException(this.message);
  final String message;
  @override
  String toString() => 'StorageException: $message';
}
