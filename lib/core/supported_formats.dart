/// Input formats supported in V1.0 (docs/MEDIASPLIT_PRO_MASTER_SPEC.md §10).
class SupportedFormats {
  const SupportedFormats._();

  static const video = ['mp4', 'mov', 'mkv', 'avi', 'webm'];
  static const audio = ['mp3', 'wav', 'aac', 'm4a', 'flac'];
  static const all = [...video, ...audio];

  static bool isVideo(String extension) =>
      video.contains(extension.toLowerCase());

  static bool isAudio(String extension) =>
      audio.contains(extension.toLowerCase());
}
