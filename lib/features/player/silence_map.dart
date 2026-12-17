import 'dart:convert';
import 'dart:typed_data';

/// One stretch of a downloaded episode to jump over, in milliseconds.
class SilenceRange {
  const SilenceRange(this.startMs, this.endMs);

  final int startMs;
  final int endMs;

  int get lengthMs => endMs - startMs;

  @override
  bool operator ==(Object other) =>
      other is SilenceRange && other.startMs == startMs && other.endMs == endMs;

  @override
  int get hashCode => Object.hash(startMs, endMs);

  @override
  String toString() => 'SilenceRange($startMs, $endMs)';
}

/// The silences found in one downloaded file, stored on its download job so
/// the file is scanned once.
class SilenceMap {
  const SilenceMap(this.ranges, {this.failed = false});

  /// The scan could not read the file; it is not tried again.
  const SilenceMap.failed() : ranges = const <SilenceRange>[], failed = true;

  /// Bumped when [SilenceDetector] changes enough that older maps should be
  /// made again.
  static const version = 1;

  final List<SilenceRange> ranges;
  final bool failed;

  int get skippedMs => ranges.fold(0, (total, range) => total + range.lengthMs);

  /// Start and end of each range, flattened, for the audio handler.
  List<int> toFlatList() => [
    for (final range in ranges) ...[range.startMs, range.endMs],
  ];

  static List<SilenceRange> fromFlatList(List<Object?> flat) => [
    for (var index = 0; index + 1 < flat.length; index += 2)
      if (flat[index] case final int start)
        if (flat[index + 1] case final int end)
          if (end > start) SilenceRange(start, end),
  ];

  String encode() =>
      jsonEncode({'v': version, if (failed) 'failed': true, 'r': toFlatList()});

  /// Null when there is no map, or one from an older detector.
  static SilenceMap? decode(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    try {
      final decoded = jsonDecode(stored);
      if (decoded is! Map || decoded['v'] != version) return null;
      if (decoded['failed'] == true) return const SilenceMap.failed();
      final flat = decoded['r'];
      if (flat is! List) return null;
      return SilenceMap(fromFlatList(flat));
    } on FormatException {
      return null;
    }
  }
}

/// Finds pauses worth skipping from loudness levels: one byte per
/// [frameMs] of audio, the level in dBFS plus 100 (0 is -100 dB or quieter,
/// 100 is full scale), as the native scanners produce.
///
/// Thresholds come from the file itself, so a noisy recording and a
/// studio-quiet one both work. A pause has to last [minSilenceMs]; then all
/// but [keepBeforeMs] + [keepAfterMs] of it is skipped, so speech keeps a
/// natural beat between sentences instead of running together.
class SilenceDetector {
  const SilenceDetector({
    this.frameMs = 10,
    this.minSilenceMs = 600,
    this.keepBeforeMs = 200,
    this.keepAfterMs = 150,
    this.minSkipMs = 250,
    this.maxBlipFrames = 2,
  });

  final int frameMs;
  final int minSilenceMs;
  final int keepBeforeMs;
  final int keepAfterMs;

  /// Shorter skips are not worth a seek.
  final int minSkipMs;

  /// A click or breath this short does not end a pause.
  final int maxBlipFrames;

  SilenceMap detect(Uint8List levels) {
    // Under 5 s there is nothing to gain.
    if (levels.length * frameMs < 5000) return const SilenceMap([]);
    final threshold = this.threshold(levels);
    if (threshold == null) return const SilenceMap([]);

    final ranges = <SilenceRange>[];
    int? runStart;
    var loudStreak = 0;

    void closeRun(int endFrame) {
      final start = runStart;
      runStart = null;
      if (start == null) return;
      final startMs = start * frameMs;
      final endMs = endFrame * frameMs;
      if (endMs - startMs < minSilenceMs) return;
      final skipStart = startMs + keepBeforeMs;
      final skipEnd = endMs - keepAfterMs;
      if (skipEnd - skipStart >= minSkipMs) {
        ranges.add(SilenceRange(skipStart, skipEnd));
      }
    }

    for (var frame = 0; frame < levels.length; frame++) {
      if (levels[frame] < threshold) {
        runStart ??= frame;
        loudStreak = 0;
        continue;
      }
      if (runStart == null) continue;
      loudStreak++;
      if (loudStreak > maxBlipFrames) {
        // The pause ended where the sound began.
        closeRun(frame - loudStreak + 1);
        loudStreak = 0;
      }
    }
    closeRun(levels.length - loudStreak);
    return SilenceMap(ranges);
  }

  /// The level below which a frame counts as quiet, or null when the file
  /// has no clear gap between its quiet and loud parts (music throughout,
  /// say), where skipping would cut into it.
  int? threshold(Uint8List levels) {
    final counts = List<int>.filled(256, 0);
    for (final level in levels) {
      counts[level]++;
    }
    int percentile(double fraction) {
      final target = (levels.length * fraction).floor();
      var seen = 0;
      for (var level = 0; level < counts.length; level++) {
        seen += counts[level];
        if (seen > target) return level;
      }
      return counts.length - 1;
    }

    // The room tone: the quietest 2 %, so episodes with few pauses still
    // have one. Speech: the loudest 10 %.
    final floor = percentile(0.02);
    final speech = percentile(0.90);
    if (speech - floor < 20) return null;
    // At least 10 dB above the room tone, and never within 20 dB of speech.
    final candidate = floor + 10 > speech - 35 ? floor + 10 : speech - 35;
    return candidate < speech - 20 ? candidate : speech - 20;
  }
}
