import 'package:equatable/equatable.dart';

enum SplitMethod { byDuration, byParts }

enum NamingMode { sequential, timestamp }

class SplitConfig extends Equatable {
  const SplitConfig({
    required this.method,
    this.duration,
    this.numberOfParts,
    this.namingMode = NamingMode.sequential,
  }) : assert(
          (method == SplitMethod.byDuration && duration != null) ||
              (method == SplitMethod.byParts && numberOfParts != null),
          'duration is required for byDuration, numberOfParts for byParts',
        );

  final SplitMethod method;

  /// Target length of each clip. Required when [method] is [SplitMethod.byDuration].
  final Duration? duration;

  /// Required when [method] is [SplitMethod.byParts].
  final int? numberOfParts;

  final NamingMode namingMode;

  @override
  List<Object?> get props => [method, duration, numberOfParts, namingMode];
}
